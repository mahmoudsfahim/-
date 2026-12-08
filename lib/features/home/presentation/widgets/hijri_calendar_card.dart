import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../../core/services/hijri_calendar_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../settings/presentation/settings_screen.dart';

/// Compact Umm al-Qura Hijri date banner for the Home Screen.
/// Tapping opens a full interactive monthly Hijri calendar bottom sheet.
class HijriCalendarCard extends ConsumerWidget {
  const HijriCalendarCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dayOffset = ref.watch(hijriDayOffsetProvider);
    final now = DateTime.now();
    final hijri = HijriCalendarService.fromGregorian(now, dayOffset: dayOffset);
    final weekday = HijriCalendarService.weekdayNameAr(now);
    final gregFormatted = DateFormat('d MMMM y', 'ar').format(now);
    final daysToRajab = HijriCalendarService.daysUntilNextRajab(now, dayOffset: dayOffset);

    String? badgeLabel;
    if (hijri.isFirstOfRajab) {
      badgeLabel = '1 رجب • شهر حرام';
    } else if (hijri.isSacredMonth) {
      badgeLabel = 'من الأشهر الحرم';
    } else if (daysToRajab > 0 && daysToRajab <= 30) {
      badgeLabel = daysToRajab == 1
          ? 'غداً 1 رجب'
          : 'باقي $daysToRajab أيام على رجب';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF152920), Color(0xFF1B3529)]
              : const [Color(0xFFFFFDF7), Color(0xFFF6EFE0)],
          begin: AlignmentDirectional.centerStart,
          end: AlignmentDirectional.centerEnd,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: isDark ? 0.45 : 0.55),
          width: 1.1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => showHijriCalendarSheet(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.gold.withValues(alpha: 0.16),
                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.6)),
                  ),
                  child: const Icon(
                    Icons.nights_stay_rounded,
                    color: AppColors.gold,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$weekday، ${hijri.formattedAr}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.adaptiveHeading(isDark),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'تقويم أم القرى • $gregFormatted',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: isDark ? Colors.white70 : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (badgeLabel != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.55),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      badgeLabel,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? AppColors.gold : const Color(0xFF7A5610),
                      ),
                    ),
                  ),
                ] else
                  Icon(
                    Icons.calendar_month_rounded,
                    size: 20,
                    color: AppColors.gold.withValues(alpha: 0.85),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void showHijriCalendarSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _HijriCalendarSheet(),
  );
}

class _HijriCalendarSheet extends ConsumerStatefulWidget {
  const _HijriCalendarSheet();

  @override
  ConsumerState<_HijriCalendarSheet> createState() => _HijriCalendarSheetState();
}

class _HijriCalendarSheetState extends ConsumerState<_HijriCalendarSheet> {
  late int _displayYear;
  late int _displayMonth;

  @override
  void initState() {
    super.initState();
    final offset = ref.read(hijriDayOffsetProvider);
    final today = HijriCalendarService.fromGregorian(DateTime.now(), dayOffset: offset);
    _displayYear = today.year;
    _displayMonth = today.month;
  }

  void _changeMonth(int delta) {
    setState(() {
      var m = _displayMonth + delta;
      var y = _displayYear;
      if (m < 1) {
        m = 12;
        y -= 1;
      } else if (m > 12) {
        m = 1;
        y += 1;
      }
      _displayMonth = m;
      _displayYear = y;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dayOffset = ref.watch(hijriDayOffsetProvider);
    final today = HijriCalendarService.fromGregorian(DateTime.now(), dayOffset: dayOffset);
    final daysInMonth = HijriCalendarService.daysInMonth(_displayYear, _displayMonth);
    final firstGreg = HijriCalendarService.toGregorian(
      _displayYear,
      _displayMonth,
      1,
      dayOffset: dayOffset,
    );
    // Grid starts on Saturday (index 0) -> Sunday (1) .. Friday (6)
    final startOffset = (firstGreg.weekday + 1) % 7;
    final isSacred = HijriDate.sacredMonths.contains(_displayMonth);
    final monthName = HijriDate.monthNamesAr[_displayMonth - 1];

    const weekdayHeaders = ['سبت', 'أحد', 'إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة'];

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF13221B) : const Color(0xFFFFFDF7),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: AppColors.gold.withValues(alpha: 0.55), width: 1.5),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              IconButton(
                onPressed: () => _changeMonth(-1),
                icon: const Icon(Icons.chevron_right_rounded),
                tooltip: 'الشهر السابق',
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      '$monthName $_displayYear هـ',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.adaptiveHeading(isDark),
                      ),
                    ),
                    if (isSacred)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _displayMonth == 7
                              ? 'شهر رجب • من الأشهر الحرم'
                              : 'من الأشهر الحرم',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isDark ? AppColors.gold : const Color(0xFF7A5610),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _changeMonth(1),
                icon: const Icon(Icons.chevron_left_rounded),
                tooltip: 'الشهر التالي',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: weekdayHeaders
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white60 : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 1.05,
            ),
            itemCount: startOffset + daysInMonth,
            itemBuilder: (context, index) {
              if (index < startOffset) {
                return const SizedBox.shrink();
              }
              final day = index - startOffset + 1;
              final isToday = _displayYear == today.year &&
                  _displayMonth == today.month &&
                  day == today.day;
              final isFirstRajab = _displayMonth == 7 && day == 1;

              return Container(
                decoration: BoxDecoration(
                  color: isToday
                      ? AppColors.emerald
                      : isFirstRajab
                          ? AppColors.gold.withValues(alpha: 0.22)
                          : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: isFirstRajab && !isToday
                      ? Border.all(color: AppColors.gold, width: 1.2)
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$day',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: (isToday || isFirstRajab)
                        ? FontWeight.bold
                        : FontWeight.w500,
                    color: isToday
                        ? Colors.white
                        : isFirstRajab
                            ? AppColors.gold
                            : (isDark ? Colors.white : AppColors.adaptiveHeading(isDark)),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.25)),
            ),
            child: Text(
              'الأشهر الحرم الأربعة: ذو القعدة، ذو الحجة، محرم، ورجب.'
              '${dayOffset != 0 ? '\nالتعديل اليدوي الحالي: ${dayOffset > 0 ? '+$dayOffset' : '$dayOffset'} يوم.' : ''}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11.5,
                color: isDark ? Colors.white70 : AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}