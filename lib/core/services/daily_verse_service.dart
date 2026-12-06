import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

class DailyVerse {
  final String text;
  final String surahName;
  final int surahNumber;
  final int ayahNumber;
  final int pageNumber;

  const DailyVerse({
    required this.text,
    required this.surahName,
    required this.surahNumber,
    required this.ayahNumber,
    required this.pageNumber,
  });
}

class DailyVerseService {
  static const List<DailyVerse> _verses = [
    DailyVerse(
      text: 'أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ',
      surahName: 'الرعد',
      surahNumber: 13,
      ayahNumber: 28,
      pageNumber: 252,
    ),
    DailyVerse(
      text: 'لَا يُكَلِّفُ اللَّهُ نَفْسًا إِلَّا وُسْعَهَا',
      surahName: 'البقرة',
      surahNumber: 2,
      ayahNumber: 286,
      pageNumber: 49,
    ),
    DailyVerse(
      text: 'فَإِنَّ مَعَ الْعُسْرِ يُسْرًا ۝ إِنَّ مَعَ الْعُسْرِ يُسْرًا',
      surahName: 'الشرح',
      surahNumber: 94,
      ayahNumber: 5,
      pageNumber: 596,
    ),
    DailyVerse(
      text: 'وَمَنْ يَتَوَكَّلْ عَلَى اللَّهِ فَهُوَ حَسْبُهُ',
      surahName: 'الطلاق',
      surahNumber: 65,
      ayahNumber: 3,
      pageNumber: 558,
    ),
    DailyVerse(
      text: 'وَقَالَ رَبُّكُمُ ادْعُونِي أَسْتَجِبْ لَكُمْ',
      surahName: 'غافر',
      surahNumber: 40,
      ayahNumber: 60,
      pageNumber: 474,
    ),
    DailyVerse(
      text: 'وَإِذَا سَأَلَكَ عِبَادِي عَنِّي فَإِنِّي قَرِيبٌ أُجِيبُ دَعْوَةَ الدَّاعِ إِذَا دَعَانِ',
      surahName: 'البقرة',
      surahNumber: 2,
      ayahNumber: 186,
      pageNumber: 28,
    ),
    DailyVerse(
      text: 'قُلْ يَا عِبَادِيَ الَّذِينَ أَسْرَفُوا عَلَىٰ أَنْفُسِهِمْ لَا تَقْنَطُوا مِنْ رَحْمَةِ اللَّهِ',
      surahName: 'الزمر',
      surahNumber: 39,
      ayahNumber: 53,
      pageNumber: 464,
    ),
    DailyVerse(
      text: 'لَا إِلَٰهَ إِلَّا أَنْتَ سُبْحَانَكَ إِنِّي كُنْتُ مِنَ الظَّالِمِينَ',
      surahName: 'الأنبياء',
      surahNumber: 21,
      ayahNumber: 87,
      pageNumber: 329,
    ),
    DailyVerse(
      text: 'قَالَ لَا تَخَافَا ۖ إِنَّنِي مَعَكُمَا أَسْمَعُ وَأَرَىٰ',
      surahName: 'طه',
      surahNumber: 20,
      ayahNumber: 46,
      pageNumber: 314,
    ),
    DailyVerse(
      text: 'رَبَّنَا آتِنَا مِنْ لَدُنْكَ رَحْمَةً وَهَيِّئْ لَنَا مِنْ أَمْرِنَا رَشَدًا',
      surahName: 'الكهف',
      surahNumber: 18,
      ayahNumber: 10,
      pageNumber: 294,
    ),
    DailyVerse(
      text: 'وَلَا تَهِنُوا وَلَا تَحْزَنُوا وَأَنْتُمُ الْأَعْلَوْنَ إِنْ كُنْتُمْ مُؤْمِنِينَ',
      surahName: 'آل عمران',
      surahNumber: 3,
      ayahNumber: 139,
      pageNumber: 67,
    ),
    DailyVerse(
      text: 'لَئِنْ شَكَرْتُمْ لَأَزِيدَنَّكُمْ',
      surahName: 'إبراهيم',
      surahNumber: 14,
      ayahNumber: 7,
      pageNumber: 256,
    ),
    DailyVerse(
      text: 'فَاذْكُرُونِي أَذْكُرْكُمْ وَاشْكُرُوا لِي وَلَا تَكْفُرُونِ',
      surahName: 'البقرة',
      surahNumber: 2,
      ayahNumber: 152,
      pageNumber: 23,
    ),
    DailyVerse(
      text: 'وَمَا تَوْفِيقِي إِلَّا بِاللَّهِ ۚ عَلَيْهِ تَوَكَّلْتُ وَإِلَيْهِ أُنِيبُ',
      surahName: 'هود',
      surahNumber: 11,
      ayahNumber: 88,
      pageNumber: 231,
    ),
    DailyVerse(
      text: 'إِنَّ اللَّهَ مَعَ الَّذِينَ اتَّقَوْا وَالَّذِينَ هُمْ مُحْسِنُونَ',
      surahName: 'النحل',
      surahNumber: 16,
      ayahNumber: 128,
      pageNumber: 281,
    ),
    DailyVerse(
      text: 'هُوَ الَّذِي أَنْزَلَ السَّكِينَةَ فِي قُلُوبِ الْمُؤْمِنِينَ لِيَزْدَادُوا إِيمَانًا مَعَ إِيمَانِهِمْ',
      surahName: 'الفتح',
      surahNumber: 48,
      ayahNumber: 4,
      pageNumber: 511,
    ),
    DailyVerse(
      text: 'وَلَسَوْفَ يُعْطِيكَ رَبُّكَ فَتَرْضَىٰ',
      surahName: 'الضحى',
      surahNumber: 93,
      ayahNumber: 5,
      pageNumber: 596,
    ),
    DailyVerse(
      text: 'وَهُوَ مَعَكُمْ أَيْنَ مَا كُنْتُمْ ۚ وَاللَّهُ بِمَا تَعْمَلُونَ بَصِيرٌ',
      surahName: 'الحديد',
      surahNumber: 57,
      ayahNumber: 4,
      pageNumber: 537,
    ),
    DailyVerse(
      text: 'مَا يَفْتَحِ اللَّهُ لِلنَّاسِ مِنْ رَحْمَةٍ فَلَا مُمْسِكَ لَهَا',
      surahName: 'فاطر',
      surahNumber: 35,
      ayahNumber: 2,
      pageNumber: 434,
    ),
    DailyVerse(
      text: 'فَإِنْ تَوَلَّوْا فَقُلْ حَسْبِيَ اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ ۖ عَلَيْهِ تَوَكَّلْتُ',
      surahName: 'التوبة',
      surahNumber: 9,
      ayahNumber: 129,
      pageNumber: 207,
    ),
    DailyVerse(
      text: 'تَبَارَكَ الَّذِي بِيَدِهِ الْمُلْكُ وَهُوَ عَلَىٰ كُلِّ شَيْءٍ قَدِيرٌ',
      surahName: 'الملك',
      surahNumber: 67,
      ayahNumber: 1,
      pageNumber: 562,
    ),
  ];

  static DailyVerse getTodayVerse() {
    final now = DateTime.now();
    // Deterministic index per day
    final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays;
    final index = (dayOfYear + now.year) % _verses.length;
    return _verses[index];
  }

  /// مزامنة «آية اليوم» مع ودجت الشاشة الرئيسية في أندرويد
  static Future<void> syncHomeWidget([DailyVerse? verse]) async {
    final current = verse ?? getTodayVerse();
    try {
      await HomeWidget.saveWidgetData<String>('daily_verse_title', 'آية اليوم');
      await HomeWidget.saveWidgetData<String>(
        'daily_verse_text',
        '﴿ ${current.text} ﴾',
      );
      await HomeWidget.saveWidgetData<String>(
        'daily_verse_reference',
        'سورة ${current.surahName} • الآية ${current.ayahNumber}',
      );
      await HomeWidget.saveWidgetData<int>(
        'daily_verse_page',
        current.pageNumber,
      );
      await HomeWidget.updateWidget(
        androidName: 'DailyVerseWidgetProvider',
        qualifiedAndroidName: 'com.jood.quran.DailyVerseWidgetProvider',
      );
    } catch (e) {
      debugPrint('DailyVerseService.syncHomeWidget skipped/failed: $e');
    }
  }
}

final dailyVerseProvider = Provider<DailyVerse>((ref) {
  return DailyVerseService.getTodayVerse();
});
