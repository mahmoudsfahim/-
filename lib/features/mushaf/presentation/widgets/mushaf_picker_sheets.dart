import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../quran/domain/models/surah.dart';
import '../../data/quran_repository.dart';
import 'mushaf_wahy_widgets.dart';

const Color _emeraldHighlight = Color(0xFF114232);

/// Interactive Mushaf page header bar featuring tappable Surah and Juz
/// selector triggers alongside the optional fullscreen 'إظهار القوائم' pill.
class MushafHeaderBar extends StatelessWidget {
  final String surahTitle;
  final int juzNumber;
  final bool isDark;
  final bool isFullscreen;
  final VoidCallback? onSurahTap;
  final VoidCallback? onJuzTap;
  final VoidCallback? onShowMenus;

  const MushafHeaderBar({
    super.key,
    required this.surahTitle,
    required this.juzNumber,
    required this.isDark,
    this.isFullscreen = false,
    this.onSurahTap,
    this.onJuzTap,
    this.onShowMenus,
  });

  @override
  Widget build(BuildContext context) {
    final headingColor = AppColors.adaptiveHeading(isDark);
    final screenWidth = MediaQuery.sizeOf(context).width;

    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        isFullscreen ? 6 : 3,
        12,
        isFullscreen ? 6 : 3,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  flex: 3,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: onSurahTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                surahTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Amiri',
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: headingColor,
                                ),
                              ),
                            ),
                            if (onSurahTap != null) ...[
                              const SizedBox(width: 2),
                              Icon(
                                Icons.arrow_drop_down_rounded,
                                size: 18,
                                color: headingColor.withValues(alpha: 0.85),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Material(
                      color: AppColors.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: onJuzTap,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.gold.withValues(alpha: 0.35),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'الجزء $juzNumber',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.gold,
                                ),
                              ),
                              if (onJuzTap != null) ...[
                                const SizedBox(width: 1),
                                const Icon(
                                  Icons.arrow_drop_down_rounded,
                                  size: 15,
                                  color: AppColors.gold,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isFullscreen && onShowMenus != null) ...[
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: screenWidth * 0.35),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Material(
                  color: (isDark ? Colors.black : _emeraldHighlight).withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: onShowMenus,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.fullscreen_exit,
                            color: AppColors.goldLight,
                            size: 16,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'إظهار القوائم',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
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
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens an RTL modal bottom sheet listing all 114 Surahs with search and active highlight.
Future<void> showSurahPickerSheet({
  required BuildContext context,
  required List<Surah> surahs,
  required int activeSurahNumber,
  required ValueChanged<Surah> onSelectSurah,
  bool isLoading = false,
  MushafPaperPalette? palette,
}) {
  final isDark = palette?.isDark ?? (Theme.of(context).brightness == Brightness.dark);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    barrierColor: Colors.black.withValues(alpha: 0.65),
    backgroundColor: palette?.surfaceBg ?? (isDark ? AppColors.bgDarkSlate : AppColors.bgCreamLight),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      final body = SafeArea(
        top: false,
      child: Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        minChildSize: 0.45,
        expand: false,
        builder: (_, scrollController) {
          return Column(
            children: [
              _PickerSheetHeader(
                title: 'اختر السورة',
                subtitle: '${surahs.length} سورة • مرتبة حسب المصحف',
                icon: Icons.menu_book_rounded,
                isDark: isDark,
                onClose: () => Navigator.pop(ctx),
              ),
              Expanded(
                child: SurahPickerList(
                  surahs: surahs,
                  activeSurahNumber: activeSurahNumber,
                  isLoading: isLoading,
                  scrollController: scrollController,
                  onSelectSurah: (surah) {
                    Navigator.pop(ctx);
                    onSelectSurah(surah);
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
    );
      return palette != null ? MushafSheetThemeScope(palette: palette, child: body) : body;
    },
  );
}

/// Opens an RTL modal bottom sheet listing all 30 Juzs with active highlight.
Future<void> showJuzPickerSheet({
  required BuildContext context,
  required List<Juz> juzList,
  required int activeJuzNumber,
  required ValueChanged<Juz> onSelectJuz,
  bool isLoading = false,
  MushafPaperPalette? palette,
}) {
  final isDark = palette?.isDark ?? (Theme.of(context).brightness == Brightness.dark);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    barrierColor: Colors.black.withValues(alpha: 0.65),
    backgroundColor: palette?.surfaceBg ?? (isDark ? AppColors.bgDarkSlate : AppColors.bgCreamLight),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      final body = SafeArea(
        top: false,
      child: Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        minChildSize: 0.45,
        expand: false,
        builder: (_, scrollController) {
          return Column(
            children: [
              _PickerSheetHeader(
                title: 'اختر الجزء',
                subtitle: 'الأجزاء الثلاثون في القرآن الكريم',
                icon: Icons.auto_stories_rounded,
                isDark: isDark,
                onClose: () => Navigator.pop(ctx),
              ),
              Expanded(
                child: JuzPickerList(
                  juzList: juzList,
                  activeJuzNumber: activeJuzNumber,
                  isLoading: isLoading,
                  scrollController: scrollController,
                  onSelectJuz: (juz) {
                    Navigator.pop(ctx);
                    onSelectJuz(juz);
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
    );
      return palette != null ? MushafSheetThemeScope(palette: palette, child: body) : body;
    },
  );
}

class _PickerSheetHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isDark;
  final VoidCallback onClose;

  const _PickerSheetHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isDark,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.gold.withValues(alpha: 0.28),
          ),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _emeraldHighlight.withValues(alpha: isDark ? 0.55 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.4),
                  ),
                ),
                child: Icon(icon, size: 18, color: AppColors.gold),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.adaptiveHeading(isDark),
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: AppColors.adaptiveSecondaryText(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'إغلاق',
                icon: Icon(
                  Icons.close_rounded,
                  color: AppColors.adaptiveSecondaryText(isDark),
                ),
                onPressed: onClose,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Reusable searchable RTL list of Surahs highlighting the active Surah.
class SurahPickerList extends StatefulWidget {
  final List<Surah> surahs;
  final int? activeSurahNumber;
  final bool isLoading;
  final ScrollController? scrollController;
  final ValueChanged<Surah> onSelectSurah;

  const SurahPickerList({
    super.key,
    required this.surahs,
    required this.onSelectSurah,
    this.activeSurahNumber,
    this.isLoading = false,
    this.scrollController,
  });

  @override
  State<SurahPickerList> createState() => _SurahPickerListState();
}

class _SurahPickerListState extends State<SurahPickerList> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final normFilter = QuranRepository.normalizeArabic(_query.trim());
    final rawTrim = _query.trim();

    final filtered = normFilter.isEmpty && rawTrim.isEmpty
        ? widget.surahs
        : widget.surahs.where((s) {
            final nameMatch = QuranRepository.normalizeArabic(s.name).contains(normFilter);
            final numMatch = s.number.toString() == rawTrim;
            return nameMatch || numMatch;
          }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: TextField(
            textDirection: TextDirection.rtl,
            decoration: InputDecoration(
              hintText: 'ابحث باسم السورة أو رقمها...',
              hintStyle: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                color: AppColors.adaptiveSecondaryText(isDark),
              ),
              prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.gold),
              isDense: true,
              filled: true,
              fillColor: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : AppColors.surfaceWarmLight,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.gold.withValues(alpha: 0.3)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.gold.withValues(alpha: 0.25)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.gold, width: 1.3),
              ),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: widget.isLoading && widget.surahs.isEmpty
              ? const Center(child: CircularProgressIndicator(color: AppColors.gold))
              : filtered.isEmpty
                  ? Center(
                      child: Text(
                        'لم يتم العثور على سورة مطابقة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          color: AppColors.adaptiveSecondaryText(isDark),
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: widget.scrollController,
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      itemCount: filtered.length,
                      itemBuilder: (_, idx) {
                        final s = filtered[idx];
                        final isActive = s.number == widget.activeSurahNumber;
                        return _SelectorTile(
                          numberLabel: '${s.number}',
                          title: 'سورة ${s.name}',
                          titleFontFamily: 'Amiri',
                          titleFontSize: 18,
                          subtitle: '${s.revelationType} • ${s.numberOfAyahs} آيات • الجزء ${s.juzNumber}',
                          pageLabel: 'صـ ${s.pageNumber}',
                          isActive: isActive,
                          isDark: isDark,
                          onTap: () => widget.onSelectSurah(s),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

/// Reusable RTL list of Juzs (1..30) highlighting the active Juz.
class JuzPickerList extends StatelessWidget {
  final List<Juz> juzList;
  final int? activeJuzNumber;
  final bool isLoading;
  final ScrollController? scrollController;
  final ValueChanged<Juz> onSelectJuz;

  const JuzPickerList({
    super.key,
    required this.juzList,
    required this.onSelectJuz,
    this.activeJuzNumber,
    this.isLoading = false,
    this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isLoading && juzList.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: AppColors.gold));
    }

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      itemCount: juzList.length,
      itemBuilder: (_, idx) {
        final j = juzList[idx];
        final isActive = j.number == activeJuzNumber;
        return _SelectorTile(
          numberLabel: '${j.number}',
          title: 'الجزء ${j.number} — ${j.name}',
          titleFontFamily: 'Cairo',
          titleFontSize: 14.5,
          subtitle: j.startAyahDesc,
          pageLabel: 'صـ ${j.startPage}',
          isActive: isActive,
          isDark: isDark,
          onTap: () => onSelectJuz(j),
        );
      },
    );
  }
}

class _SelectorTile extends StatelessWidget {
  final String numberLabel;
  final String title;
  final String titleFontFamily;
  final double titleFontSize;
  final String subtitle;
  final String pageLabel;
  final bool isActive;
  final bool isDark;
  final VoidCallback onTap;

  const _SelectorTile({
    required this.numberLabel,
    required this.title,
    required this.titleFontFamily,
    required this.titleFontSize,
    required this.subtitle,
    required this.pageLabel,
    required this.isActive,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeBg = isDark
        ? _emeraldHighlight.withValues(alpha: 0.72)
        : _emeraldHighlight;
    final cardBg = isActive
        ? activeBg
        : (isDark ? const Color(0xFF1A2822) : Colors.white);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3.5),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive
              ? AppColors.gold
              : AppColors.gold.withValues(alpha: isDark ? 0.2 : 0.22),
          width: isActive ? 1.4 : 0.9,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: isActive
                    ? AppColors.gold
                    : AppColors.gold.withValues(alpha: 0.16),
                foregroundColor: isActive
                    ? _emeraldHighlight
                    : AppColors.adaptiveHeading(isDark),
                child: Text(
                  numberLabel,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: titleFontFamily,
                        fontSize: titleFontSize,
                        fontWeight: FontWeight.bold,
                        color: isActive
                            ? Colors.white
                            : AppColors.adaptiveHeading(isDark),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: isActive
                            ? AppColors.goldLight
                            : AppColors.adaptiveSecondaryText(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isActive
                          ? Colors.white.withValues(alpha: 0.14)
                          : AppColors.gold.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      pageLabel,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isActive ? AppColors.goldLight : AppColors.gold,
                      ),
                    ),
                  ),
                  if (isActive) ...[
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: AppColors.goldLight,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
