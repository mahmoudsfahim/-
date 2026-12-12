/// Pure-Dart Umm al-Qura Hijri Calendar Service (zero external dependencies).
/// Uses official Umm al-Qura month-start Julian Day data for 1440–1460 AH
/// (2018–2039 CE) with standard tabular Islamic calendar fallback outside that range.
class HijriDate {
  final int year;
  final int month; // 1..12
  final int day; // 1..30

  const HijriDate({
    required this.year,
    required this.month,
    required this.day,
  });

  static const List<String> monthNamesAr = [
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];

  static const Set<int> sacredMonths = {1, 7, 11, 12};

  String get monthNameAr => monthNamesAr[(month - 1).clamp(0, 11)];

  bool get isSacredMonth => sacredMonths.contains(month);

  bool get isRajab => month == 7;

  bool get isFirstOfRajab => month == 7 && day == 1;

  String get formattedAr => '$day $monthNameAr $year هـ';

  String get formattedShortAr => '$day $monthNameAr';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HijriDate &&
          year == other.year &&
          month == other.month &&
          day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')} AH';
}

/// Represents an upcoming 1st-of-Hijri-month occurrence and its corresponding
/// adjusted Gregorian [scheduledDateTime].
class UpcomingHijriMonthStart {
  final HijriDate hijriDate;
  final DateTime scheduledDateTime;

  const UpcomingHijriMonthStart({
    required this.hijriDate,
    required this.scheduledDateTime,
  });
}

class HijriCalendarService {
  HijriCalendarService._();

  static const int _tableStartYear = 1440;

  /// Month length bitmasks per Hijri year (1440..1460 AH) matching Umm al-Qura calendar.
  /// Bit (m - 1) == 1 means month `m` (1..12) has 30 days; 0 means 29 days.
  /// Anchor: 1 Muharram 1440 AH = 2018-09-11 (JDN 2458373).
  static const int _anchorJdn1440 = 2458373;

  static const List<int> _ummAlQuraYearMasks = [
    // 1440 (354d): 29,30,30,30,29,30,29,29,30,29,30,29 -> 2018-09-11
    0x0556,
    // 1441 (355d): 29,30,30,29,30,30,29,30,29,30,29,30 -> 2019-08-31
    0x0AB6,
    // 1442 (354d): 29,30,29,30,30,29,30,30,29,30,29,29 -> 2020-08-20
    0x02DA,
    // 1443 (354d): 30,29,30,29,30,29,30,30,29,30,30,29 -> 2021-08-09
    0x06D5,
    // 1444 (354d): 30,29,29,30,29,30,29,30,29,30,30,29 -> 2022-07-30
    0x06A9,
    // 1445 (354d): 30,29,30,29,29,30,29,30,30,29,30,29 -> 2023-07-19
    0x05A5,
    // 1446 (354d): 29,30,29,30,29,30,30,29,30,29,30,29 -> 2024-07-07 (1 Rajab = 2025-01-01)
    0x056A,
    // 1447 (355d): 29,30,29,30,30,29,30,29,30,29,30,30 -> 2025-06-26 (1 Rajab = 2025-12-21)
    0x0D5A,
    // 1448 (355d): 29,30,29,30,29,30,30,29,30,30,29,30 -> 2026-06-16 (1 Rajab = 2026-12-10)
    0x0B6A,
    // 1449 (354d): 29,30,29,29,30,30,29,30,30,29,30,29 -> 2027-06-06 (1 Rajab = 2027-11-30)
    0x05B2,
    // 1450 (354d): 30,29,30,29,29,30,29,30,30,29,30,29 -> 2028-05-25 (1 Rajab = 2028-11-18)
    0x05A5,
    // 1451 (355d): 30,29,30,29,30,29,29,30,30,29,30,30 -> 2029-05-14
    0x0D95,
    // 1452 (354d): 29,30,29,30,29,30,29,29,30,30,29,30 -> 2030-05-04
    0x0B2A,
    // 1453 (354d): 29,30,30,29,30,29,30,29,29,30,30,29 -> 2031-04-23
    0x0656,
    // 1454 (355d): 30,29,30,30,29,30,29,30,29,29,30,30 -> 2032-04-11
    0x0CAD,
    // 1455 (354d): 29,30,29,30,30,29,30,29,30,29,29,30 -> 2033-04-01
    0x095A,
    // 1456 (354d): 30,29,30,29,30,30,29,30,29,30,29,29 -> 2034-03-21
    0x02B5,
    // 1457 (355d): 30,30,29,30,29,30,29,30,30,29,30,29 -> 2035-03-10
    0x05AB,
    // 1458 (354d): 29,30,30,29,30,29,30,29,30,30,29,29 -> 2036-02-28
    0x0356,
    // 1459 (354d): 30,29,30,30,29,30,29,30,29,30,30,29 -> 2037-02-16
    0x06AD,
    // 1460 (355d): 30,29,30,29,30,30,29,30,29,30,29,30 -> 2038-02-05
    0x0AB5,
  ];

  static final List<int> _yearStartJdns = _buildYearStartJdns();

  static List<int> _buildYearStartJdns() {
    final list = <int>[_anchorJdn1440];
    int cur = _anchorJdn1440;
    for (final mask in _ummAlQuraYearMasks) {
      int yearDays = 0;
      for (int m = 0; m < 12; m++) {
        yearDays += ((mask >> m) & 1) == 1 ? 30 : 29;
      }
      cur += yearDays;
      list.add(cur);
    }
    return list;
  }

  /// Convert Gregorian date (year, month, day) to Julian Day Number (JDN).
  static int gregorianToJdn(int y, int m, int d) {
    final a = (14 - m) ~/ 12;
    final y2 = y + 4800 - a;
    final m2 = m + 12 * a - 3;
    return d +
        (153 * m2 + 2) ~/ 5 +
        365 * y2 +
        y2 ~/ 4 -
        y2 ~/ 100 +
        y2 ~/ 400 -
        32045;
  }

  /// Convert Julian Day Number (JDN) to Gregorian [DateTime].
  static DateTime jdnToGregorian(int jdn) {
    final a = jdn + 32044;
    final b = (4 * a + 3) ~/ 146097;
    final c = a - (146097 * b) ~/ 4;
    final d = (4 * c + 3) ~/ 1461;
    final e = c - (1461 * d) ~/ 4;
    final m = (5 * e + 2) ~/ 153;
    final day = e - (153 * m + 2) ~/ 5 + 1;
    final month = m + 3 - 12 * (m ~/ 10);
    final year = 100 * b + d - 4800 + (m ~/ 10);
    return DateTime(year, month, day);
  }

  /// Number of days (29 or 30) in the given Hijri month.
  static int daysInMonth(int hYear, int hMonth) {
    final idx = hYear - _tableStartYear;
    if (idx >= 0 && idx < _ummAlQuraYearMasks.length) {
      final mask = _ummAlQuraYearMasks[idx];
      return ((mask >> (hMonth - 1)) & 1) == 1 ? 30 : 29;
    }
    // Standard tabular Islamic fallback
    if (hMonth.isOdd) return 30;
    if (hMonth == 12 && _isTabularLeapYear(hYear)) return 30;
    return 29;
  }

  static bool _isTabularLeapYear(int hYear) {
    return ((11 * hYear + 14) % 30) < 11;
  }

  static int _hijriToJdn(int hYear, int hMonth, int hDay) {
    final idx = hYear - _tableStartYear;
    if (idx >= 0 && idx < _ummAlQuraYearMasks.length) {
      int jdn = _yearStartJdns[idx];
      final mask = _ummAlQuraYearMasks[idx];
      for (int m = 0; m < hMonth - 1; m++) {
        jdn += ((mask >> m) & 1) == 1 ? 30 : 29;
      }
      return jdn + (hDay - 1);
    }
    // Standard tabular Islamic epoch (JDN 1948440)
    return hDay +
        (29.5 * (hMonth - 1)).ceil() +
        (hYear - 1) * 354 +
        (3 + 11 * hYear) ~/ 30 +
        1948439;
  }

  static HijriDate _jdnToHijri(int jdn) {
    final lastJdn = _yearStartJdns.last;
    if (jdn >= _anchorJdn1440 && jdn < lastJdn) {
      int yearIdx = 0;
      for (int i = 0; i < _ummAlQuraYearMasks.length; i++) {
        if (jdn >= _yearStartJdns[i] && jdn < _yearStartJdns[i + 1]) {
          yearIdx = i;
          break;
        }
      }
      int rem = jdn - _yearStartJdns[yearIdx];
      final mask = _ummAlQuraYearMasks[yearIdx];
      int month = 1;
      for (int m = 0; m < 12; m++) {
        final len = ((mask >> m) & 1) == 1 ? 30 : 29;
        if (rem < len) {
          month = m + 1;
          break;
        }
        rem -= len;
      }
      return HijriDate(
        year: _tableStartYear + yearIdx,
        month: month,
        day: rem + 1,
      );
    }

    // Tabular Islamic fallback
    final l = jdn - 1948440 + 10632;
    final n = (l - 1) ~/ 10631;
    final l2 = l - 10631 * n + 354;
    final j = ((10985 - l2) ~/ 5316) * ((50 * l2) ~/ 17719) +
        (l2 ~/ 5670) * ((43 * l2) ~/ 15238);
    final l3 = l2 -
        ((30 - j) ~/ 15) * ((17719 * j) ~/ 50) -
        (j ~/ 16) * ((15238 * j) ~/ 43) +
        29;
    final month = (24 * l3) ~/ 709;
    final day = l3 - (709 * month) ~/ 24;
    final year = 30 * n + j - 30;
    return HijriDate(year: year, month: month, day: day);
  }

  /// Convert a Gregorian [DateTime] to [HijriDate], applying optional [dayOffset] (-2..+2).
  static HijriDate fromGregorian(DateTime date, {int dayOffset = 0}) {
    final clampedOffset = dayOffset.clamp(-2, 2);
    final jdn = gregorianToJdn(date.year, date.month, date.day) + clampedOffset;
    return _jdnToHijri(jdn);
  }

  /// Convert a [HijriDate] to Gregorian [DateTime], accounting for [dayOffset] (-2..+2).
  static DateTime toGregorian(int hYear, int hMonth, int hDay, {int dayOffset = 0}) {
    final clampedOffset = dayOffset.clamp(-2, 2);
    final jdn = _hijriToJdn(hYear, hMonth, hDay) - clampedOffset;
    return jdnToGregorian(jdn);
  }

  /// Returns the next [count] upcoming occurrences of **1st of each Hijri month**
  /// (at [hour]:[minute] local time), respecting the user's Hijri [dayOffset].
  static List<UpcomingHijriMonthStart> upcomingHijriMonthStarts(
    DateTime now, {
    int count = 12,
    int dayOffset = 0,
    int hour = 8,
    int minute = 0,
  }) {
    final currentHijri = fromGregorian(now, dayOffset: dayOffset);
    int targetYear = currentHijri.year;
    int targetMonth = currentHijri.month;
    final results = <UpcomingHijriMonthStart>[];

    while (results.length < count) {
      final greg = toGregorian(targetYear, targetMonth, 1, dayOffset: dayOffset);
      final candidate = DateTime(greg.year, greg.month, greg.day, hour, minute);
      if (candidate.isAfter(now)) {
        results.add(
          UpcomingHijriMonthStart(
            hijriDate: HijriDate(year: targetYear, month: targetMonth, day: 1),
            scheduledDateTime: candidate,
          ),
        );
      }
      targetMonth++;
      if (targetMonth > 12) {
        targetMonth = 1;
        targetYear++;
      }
    }
    return results;
  }

  /// Returns the next [count] upcoming occurrences of **1 Rajab** (at [hour]:[minute] local time).
  static List<DateTime> upcomingRajabDates(
    DateTime now, {
    int count = 3,
    int dayOffset = 0,
    int hour = 8,
    int minute = 0,
  }) {
    final currentHijri = fromGregorian(now, dayOffset: dayOffset);
    int targetYear = currentHijri.year;
    final results = <DateTime>[];

    while (results.length < count) {
      final greg = toGregorian(targetYear, 7, 1, dayOffset: dayOffset);
      final candidate = DateTime(greg.year, greg.month, greg.day, hour, minute);
      if (candidate.isAfter(now)) {
        results.add(candidate);
      }
      targetYear++;
    }
    return results;
  }

  /// Days remaining until the next 1 Rajab (returns 0 if today is 1 Rajab).
  static int daysUntilNextRajab(DateTime now, {int dayOffset = 0}) {
    final todayHijri = fromGregorian(now, dayOffset: dayOffset);
    if (todayHijri.month == 7 && todayHijri.day == 1) return 0;
    final todayMidnight = DateTime(now.year, now.month, now.day);
    final targetYear = todayHijri.month < 7 ? todayHijri.year : todayHijri.year + 1;
    final nextRajab = toGregorian(targetYear, 7, 1, dayOffset: dayOffset);
    return nextRajab.difference(todayMidnight).inDays;
  }

  static const List<String> arabicWeekdays = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static String weekdayNameAr(DateTime date) =>
      arabicWeekdays[(date.weekday - 1).clamp(0, 6)];
}