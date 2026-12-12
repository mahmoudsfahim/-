import 'package:flutter_test/flutter_test.dart';
import 'package:jood_flutter/core/services/hijri_calendar_service.dart';
import 'package:jood_flutter/core/services/notification_service.dart';
import 'package:jood_flutter/core/utils/tajweed_parser.dart';
import 'package:jood_flutter/features/mushaf/data/mushaf_lines_repository.dart';
import 'package:jood_flutter/features/mushaf/domain/models/ayah.dart';

void main() {
  group('TajweedParser Glyph Sanitization & Combining Mark Integrity', () {
    test('replaces broken U+06DF with zero-width U+06E0', () {
      const broken = 'سَمِعُوا\u06DF وَعَرَفُوا\u06DF مَجْر\u06EAىٰهَا تَأْمَ\u06EBنَّا';
      final sanitized = TajweedParser.sanitizeUthmaniGlyphs(broken);
      expect(sanitized.contains('\u06DF'), isFalse);
      expect(sanitized.contains('\u06E0'), isTrue);
      expect(sanitized.contains('\u06EA'), isFalse);
      expect(sanitized.contains('\u065C'), isTrue);
      expect(sanitized.contains('\u06EB'), isFalse);
      expect(sanitized.contains('\u06EC'), isTrue);
    });

    test('never leaves leading combining marks detached in separate TextSpan segments', () {
      const sample = 'ٱلرَّح[p[ِي]مِ وَحَسِب[o[ُوٓ][s[اْ] م[i:1385[ِنۢ ب]َن[o[ِىٓ]';
      final segments = TajweedParser.parse(sample);
      expect(segments, isNotEmpty);

      bool isArabicCombining(int cp) =>
          (cp >= 0x0610 && cp <= 0x061A) ||
          (cp >= 0x064B && cp <= 0x065F) ||
          cp == 0x0670 ||
          (cp >= 0x06D6 && cp <= 0x06DC) ||
          (cp >= 0x06DF && cp <= 0x06E4) ||
          cp == 0x06E7 ||
          cp == 0x06E8 ||
          (cp >= 0x06EA && cp <= 0x06ED);

      for (int i = 1; i < segments.length; i++) {
        final text = segments[i].text;
        expect(text, isNotEmpty);
        expect(
          isArabicCombining(text.codeUnitAt(0)),
          isFalse,
          reason: 'Segment $i starts with detached combining mark: "$text"',
        );
      }

      // Full joined text must remain lossless
      expect(
        segments.map((s) => s.text).join(),
        'ٱلرَّحِيمِ وَحَسِبُوٓاْ مِنۢ بَنِىٓ',
      );
    });

    test('TajweedWordMapper matches words with trailing stop marks and sanitizes fallback', () {
      const ayah = Ayah(
        number: 749,
        numberInSurah: 80,
        surahNumber: 5,
        surahName: 'المائدة',
        page: 121,
        juz: 6,
        hizbQuarter: 48,
        text: 'تَرَىٰ كَثِيرًۭا مِّنْهُمْ يَتَوَلَّوْنَ ٱلَّذِينَ كَفَرُوا\u06DF ۚ',
        tajweed: 'تَرَىٰ كَثِي[a:3521[رًا م]ِّنْهُمْ يَتَوَلَّوْنَ [h:3729[ٱ]لَّذِينَ كَفَرُو[s[اْ\u200cۚ]',
      );
      final wordSegs = TajweedWordMapper.extractWordSegments(ayah);
      final resolved = TajweedWordMapper.resolveTokenSegments(
        tokenText: 'كَفَرُوا\u06DF ۚ',
        preferredWordIndex: 5,
        ayahWordSegments: wordSegs,
      );
      expect(resolved.map((s) => s.text).join().contains('\u06DF'), isFalse);
      expect(resolved.any((s) => s.ruleCode == 's'), isTrue);
    });
  });

  group('HijriCalendarService (Umm al-Qura) & Rajab Scheduling', () {
    test('converts known Umm al-Qura dates accurately', () {
      final muharram1448 = HijriCalendarService.fromGregorian(DateTime(2026, 6, 16));
      expect(muharram1448, const HijriDate(year: 1448, month: 1, day: 1));
      expect(muharram1448.isSacredMonth, isTrue);

      final rajab1448 = HijriCalendarService.fromGregorian(DateTime(2026, 12, 10));
      expect(rajab1448, const HijriDate(year: 1448, month: 7, day: 1));
      expect(rajab1448.isFirstOfRajab, isTrue);
      expect(rajab1448.isSacredMonth, isTrue);
      expect(rajab1448.monthNameAr, 'رجب');

      final dec8 = HijriCalendarService.fromGregorian(DateTime(2026, 12, 8));
      expect(dec8, const HijriDate(year: 1448, month: 6, day: 29));
      expect(HijriCalendarService.daysUntilNextRajab(DateTime(2026, 12, 8)), 2);
    });

    test('applies manual dayOffset (-2..+2) symmetrically in both directions', () {
      final base = DateTime(2026, 12, 10);
      final plusOne = HijriCalendarService.fromGregorian(base, dayOffset: 1);
      expect(plusOne, const HijriDate(year: 1448, month: 7, day: 2));

      final minusOne = HijriCalendarService.fromGregorian(base, dayOffset: -1);
      expect(minusOne, const HijriDate(year: 1448, month: 6, day: 30));

      final back = HijriCalendarService.toGregorian(1448, 7, 1, dayOffset: -1);
      expect(back, DateTime(2026, 12, 11));
    });

    test('upcomingRajabDates returns 3 consecutive future 1 Rajab dates', () {
      final now = DateTime(2026, 12, 8, 12, 0);
      final dates = HijriCalendarService.upcomingRajabDates(now, count: 3);
      expect(dates.length, 3);
      expect(dates[0], DateTime(2026, 12, 10, 8, 0));
      expect(dates[1], DateTime(2027, 11, 30, 8, 0));
      expect(dates[2], DateTime(2028, 11, 18, 8, 0));
      for (final dt in dates) {
        expect(dt.isAfter(now), isTrue);
        final h = HijriCalendarService.fromGregorian(dt);
        expect(h.month, 7);
        expect(h.day, 1);
      }
    });

    test('upcomingHijriMonthStarts returns next 12 first-of-month dates with offset & Arabic notification copy', () {
      final now = DateTime(2026, 12, 12, 17, 30); // 3 Rajab 1448 AH
      final upcoming = HijriCalendarService.upcomingHijriMonthStarts(
        now,
        count: 12,
        dayOffset: 0,
      );
      expect(upcoming.length, 12);
      expect(upcoming.first.hijriDate, const HijriDate(year: 1448, month: 8, day: 1));
      expect(upcoming[1].hijriDate, const HijriDate(year: 1448, month: 9, day: 1));
      expect(upcoming[5].hijriDate, const HijriDate(year: 1449, month: 1, day: 1));

      for (final item in upcoming) {
        expect(item.scheduledDateTime.isAfter(now), isTrue);
        expect(item.scheduledDateTime.hour, 8);
        expect(item.scheduledDateTime.minute, 0);
        final roundTrip = HijriCalendarService.fromGregorian(
          item.scheduledDateTime,
          dayOffset: 0,
        );
        expect(roundTrip, item.hijriDate);
      }

      final plusOne = HijriCalendarService.upcomingHijriMonthStarts(
        now,
        count: 2,
        dayOffset: 1,
      );
      expect(
        plusOne.first.scheduledDateTime,
        upcoming.first.scheduledDateTime.subtract(const Duration(days: 1)),
      );
      expect(
        NotificationService.hijriMonthTitle,
        'بداية شهر هجري جديد',
      );
      expect(
        NotificationService.buildHijriMonthNotificationBody(upcoming.first.hijriDate),
        'مبارك عليكم دخول شهر شعبان 1448 هـ',
      );
    });
  });
}