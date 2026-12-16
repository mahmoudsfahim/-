import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jood_flutter/core/services/admin_auth_service.dart';
import 'package:jood_flutter/core/services/daily_verse_service.dart';
import 'package:jood_flutter/core/services/user_progress_service.dart';
import 'package:jood_flutter/core/utils/tajweed_parser.dart';
import 'package:jood_flutter/features/audio/domain/models/reciter.dart';
import 'package:jood_flutter/features/jannah/data/jannah_service.dart';
import 'package:jood_flutter/features/jannah/domain/models/jannah_models.dart';
import 'package:jood_flutter/features/mushaf/data/mushaf_lines_repository.dart';
import 'package:jood_flutter/features/mushaf/data/quran_repository.dart';
import 'package:jood_flutter/features/mushaf/domain/models/ayah.dart';
import 'package:jood_flutter/features/practice/domain/models/evaluation_models.dart';
import 'package:jood_flutter/features/practice/services/gemini_recitation_service.dart';
import 'package:jood_flutter/features/practice/services/quran_whisper_service.dart';
import 'package:jood_flutter/features/practice/services/recitation_evaluator.dart';
import 'package:jood_flutter/features/tajweed/domain/models/tajweed_rule.dart';
import 'package:jood_flutter/features/tajweed/domain/models/tajweed_video.dart';

void main() {
  group('Arabic Text Normalization Tests', () {
    test('removes tashkeel and diacritics', () {
      const input = 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ';
      final normalized = QuranRepository.normalizeArabic(input);
      expect(normalized, contains('بسم الله'));
      expect(normalized, contains('الرحمن'));
      expect(normalized, contains('الرحيم'));
    });

    test('normalizes different forms of Alef to bare Alef', () {
      expect(QuranRepository.normalizeArabic('إبراهيم'), equals('ابراهيم'));
      expect(QuranRepository.normalizeArabic('أحمد'), equals('احمد'));
      expect(QuranRepository.normalizeArabic('آيات'), equals('ايات'));
      expect(QuranRepository.normalizeArabic('ٱلحمد'), equals('الحمد'));
    });

    test('normalizes Ta Marbuta and Alef Maksura', () {
      expect(QuranRepository.normalizeArabic('الصلاة'), equals('الصلاه'));
      expect(QuranRepository.normalizeArabic('موسى'), equals('موسي'));
      expect(QuranRepository.normalizeArabic('هدى'), equals('هدي'));
    });
  });

  group('Ayah Model Tests', () {
    test('Ayah serialization and copyWith', () {
      const ayah = Ayah(
        number: 1,
        numberInSurah: 1,
        text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
        surahNumber: 1,
        surahName: 'الفاتحة',
        page: 1,
        juz: 1,
        hizbQuarter: 1,
      );

      final json = ayah.toJson();
      expect(json['number'], equals(1));
      expect(json['surahName'], equals('الفاتحة'));

      final copy = ayah.copyWith(tafseer: 'تفسير تجريبي');
      expect(copy.tafseer, equals('تفسير تجريبي'));
      expect(copy.number, equals(1));
    });

    test('MushafPageData calculation', () {
      const ayah1 = Ayah(
        number: 1,
        numberInSurah: 1,
        text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
        surahNumber: 1,
        surahName: 'الفاتحة',
        page: 1,
        juz: 1,
        hizbQuarter: 1,
      );
      const pageData = MushafPageData(
        pageNumber: 1,
        ayahs: [ayah1],
        primarySurahName: 'الفاتحة',
        juzNumber: 1,
      );

      expect(pageData.pageNumber, equals(1));
      expect(pageData.ayahs.length, equals(1));
      expect(pageData.primarySurahName, equals('الفاتحة'));
    });
  });

  group('Bookmark & Progress Tests', () {
    test('BookmarkItem serialization and deserialization', () {
      final now = DateTime.now();
      final bookmark = BookmarkItem(
        id: '1_1_test',
        surahNumber: 1,
        surahName: 'الفاتحة',
        ayahNumber: 1,
        pageNumber: 1,
        ayahText: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
        label: 'حفظ يومي',
        createdAt: now,
      );

      final json = bookmark.toJson();
      final restored = BookmarkItem.fromJson(json);

      expect(restored.id, equals('1_1_test'));
      expect(restored.surahNumber, equals(1));
      expect(restored.ayahNumber, equals(1));
      expect(restored.label, equals('حفظ يومي'));
    });

    test('Khatma percentage and mastery score calculation', () {
      final progress = UserProgressState(
        readPages: const {1, 2, 3, 4, 5, 6},
        totalPracticedAyahs: 10,
        correctPracticedAyahs: 8,
        reviewNeededAyahs: 2,
        khatmaPlan: KhatmaPlan(startDate: DateTime.now(), dailyGoal: 4),
      );

      expect(progress.pagesReadCount, equals(6));
      expect(progress.remainingPages, equals(598));
      expect(progress.khatmaPercentage, closeTo(6 / 604.0, 0.001));
      expect(progress.masteryScore, equals(80));
    });

    test('KhatmaPlan model copyWith and updates', () {
      final plan = KhatmaPlan(
        name: 'ختمة رمضان المبارك',
        dailyGoal: 10,
        startDate: DateTime.now(),
      );

      final updated = plan.copyWith(dailyGoal: 20);
      expect(updated.name, equals('ختمة رمضان المبارك'));
      expect(updated.dailyGoal, equals(20));
      expect(updated.totalPages, equals(604));
    });
  });

  group('Daily Verse & Gemini Recitation Service Tests', () {
    test('DailyVerseService returns valid inspiring verse for today', () {
      final verse = DailyVerseService.getTodayVerse();
      expect(verse.text.isNotEmpty, isTrue);
      expect(verse.surahName.isNotEmpty, isTrue);
      expect(verse.pageNumber, inInclusiveRange(1, 604));
      expect(verse.surahNumber, inInclusiveRange(1, 114));
      expect(verse.ayahNumber, greaterThan(0));
    });

    test('GeminiRecitationService environment and safety defaults', () {
      expect(GeminiRecitationService.configuredModel, isNotEmpty);
      expect(GeminiRecitationService.availableModels, contains('gemini-3.8-flash'));
      expect(GeminiRecitationService.isApiKeyConfigured, isA<bool>());
    });
  });

  group('Tajweed Parser & Quran Sanitization Tests', () {
    test('TajweedParser handles nested tags cleanly without dropping characters', () {
      const nestedSample = 'وَلَا تَعْتَد[o[ُوٓ[s[اْ]‌ۚ] إِ[g[نّ]َ [h:80[ٱ]للَّهَ';
      final stripped = TajweedParser.stripMarkup(nestedSample);
      expect(stripped, equals('وَلَا تَعْتَدُوٓاْ‌ۚ إِنَّ ٱللَّهَ'));

      final segments = TajweedParser.parse(nestedSample);
      // Shaping moves the leading damma onto the preceding base letter.
      expect(segments.first.text.endsWith('دُ'), isTrue);
      expect(segments.map((s) => s.text).join(), stripped);
      expect(segments.any((s) => s.ruleCode == 'o' && s.text == 'وٓ'), isTrue);
      expect(segments.any((s) => s.ruleCode == 's' && s.text == 'اْ'), isTrue);
      expect(segments.any((s) => s.ruleCode == 'g' && s.text == 'نَّ'), isTrue);
      expect(segments.any((s) => s.ruleCode == 'h' && s.text == 'ٱ'), isTrue);
    });

    test('TajweedParser extracts scholarly Tajweed rules from ayah markup', () {
      const fatihah7 =
          'صِرَ[n[ـٰ]طَ [h:6[ٱ]لَّذِينَ أَنْعَمْتَ عَلَيْهِمْ غَيْرِ [h:7[ٱ]لْمَغْضُوبِ عَلَيْهِمْ وَلَا [h:10[ٱ][l[ل]ضّ[m[َا]ٓلّ[p[ِي]نَ';
      final spots = TajweedParser.extractWordRules(fatihah7);
      expect(spots.any((s) => s.ruleCode == 'm' && s.word.contains('ضَّآلِّينَ'.replaceAll('ّ', '').isNotEmpty ? 'ض' : '')), isTrue);
      expect(spots.any((s) => s.ruleCode == 'p'), isTrue);
    });

    test('QuranRepository sanitizes BOM and duplicated Basmalah for Ayah 1 (except Fatihah)', () {
      const raw1 = '\ufeffبِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ';
      expect(
        QuranRepository.sanitizeAyahText(raw1, 1, 1),
        equals('بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ'),
      );

      const raw2 = 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ الٓمٓ';
      expect(QuranRepository.sanitizeAyahText(raw2, 2, 1), equals('الٓمٓ'));

      const raw112 = 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ قُلْ هُوَ ٱللَّهُ أَحَدٌ';
      expect(
        QuranRepository.sanitizeAyahText(raw112, 112, 1),
        equals('قُلْ هُوَ ٱللَّهُ أَحَدٌ'),
      );
    });

    test('normalizeUthmaniExpanded matches standard modern spellings to Uthmani script', () {
      expect(QuranRepository.normalizeUthmaniExpanded('إِبْرَٰهِيمَ'), equals('ابراهيم'));
      expect(QuranRepository.normalizeUthmaniExpanded('مَٰلِكِ'), equals('مالك'));
      expect(QuranRepository.normalizeUthmaniExpanded('ٱلْكِتَٰبُ'), equals('الكتاب'));
      expect(QuranRepository.normalizeUthmaniExpanded('ٱلصَّلَوٰةَ'), equals('الصلاه'));
    });

    test('UTC calendar difference calculates day streaks reliably across midnight', () {
      final lateNight = DateTime(2026, 11, 23, 23, 55);
      final earlyMorning = DateTime(2026, 11, 24, 0, 5);
      expect(UserProgressNotifier.calculateCalendarDayDifference(lateNight, earlyMorning), equals(1));

      final sameDayMorning = DateTime(2026, 11, 24, 1, 0);
      final sameDayNight = DateTime(2026, 11, 24, 23, 30);
      expect(UserProgressNotifier.calculateCalendarDayDifference(sameDayMorning, sameDayNight), equals(0));
    });

    test('TajweedRule prioritizes Arabic categoryNameAr and parses audioUrl', () {
      final rule = TajweedRule.fromJson({
        'id': 'qalqalah_general',
        'title': 'أحكام القلقلة',
        'category': 'qalqalah',
        'categoryNameAr': 'أحكام القلقلة ومراتبها',
        'shortSummary': 'ملخص',
        'examples': [
          {
            'ayahText': 'قُلْ هُوَ اللَّهُ أَحَدٌ',
            'surahName': 'الإخلاص',
            'ayahNumber': 1,
            'ruleDetail': 'قلقلة وسطى',
            'audioUrl': 'https://everyayah.com/data/Husary_128kbps/112001.mp3',
          }
        ],
      });
      expect(rule.category, equals('أحكام القلقلة ومراتبها'));
      expect(rule.examples.first.audioUrl, equals('https://everyayah.com/data/Husary_128kbps/112001.mp3'));
    });

    test('RecitationEvaluationResult tracks 3 pillars and Tajweed warnings in mistakesList', () {
      final word = EvaluatedWord.fromJson({
        'textUthmani': 'ٱلضَّآلِّينَ',
        'status': 'tajweedWarning',
        'ruleTitle': 'قصر المد اللازم',
        'ruleCategory': 'أحكام المدود',
        'advice': 'أشبع المد بمقدار 6 حركات.',
      }, 0, 'ٱلضَّآلِّينَ');
      final res = RecitationEvaluationResult(
        surahNumber: 1,
        ayahNumber: 7,
        ayahText: 'ٱلضَّآلِّينَ',
        words: [word],
        totalScore: 82,
        memorizationScore: 100,
        pronunciationScore: 95,
        tajweedScore: 65,
        correctWordsCount: 0,
        totalWordsCount: 1,
        tajweedNotes: const ['أشبع المد اللازم'],
        isAccurate: false,
        status: RecitationStatus.hasMistakes,
      );
      expect(res.memorizationScore, equals(100));
      expect(res.tajweedScore, equals(65));
      expect(res.mistakesList.length, equals(1));
      expect(res.tajweedAlertsList.length, equals(1));
    });
  });

  group('Built-in Keyless RecitationEvaluator Tests', () {
    test('exact Uthmani match with modern Arabic transcript returns accurate', () {
      final res = RecitationEvaluator.evaluate(
        surahNumber: 1,
        ayahNumber: 4,
        canonicalAyahText: 'مَٰلِكِ يَوْمِ ٱلدِّينِ',
        spokenTranscript: 'مالك يوم الدين',
      );
      expect(res.isAccurate, isTrue);
      expect(res.status, equals(RecitationStatus.matched));
      expect(res.totalScore, greaterThanOrEqualTo(90));
      expect(res.mistakesList, isEmpty);
    });

    test('empty transcript returns unclearAudio and score 0 (never fake success)', () {
      final res = RecitationEvaluator.evaluate(
        surahNumber: 1,
        ayahNumber: 2,
        canonicalAyahText: 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ',
        spokenTranscript: '',
      );
      expect(res.isAccurate, isFalse);
      expect(res.status, equals(RecitationStatus.unclearAudio));
      expect(res.totalScore, equals(0));
    });

    test('detects skipped word cleanly via sequence alignment without desyncing tail', () {
      final res = RecitationEvaluator.evaluate(
        surahNumber: 112,
        ayahNumber: 1,
        canonicalAyahText: 'قُلْ هُوَ ٱللَّهُ أَحَدٌ',
        spokenTranscript: 'قل الله أحد',
      );
      expect(res.isAccurate, isFalse);
      expect(res.status, equals(RecitationStatus.hasMistakes));
      expect(res.correctWordsCount, equals(3));
      expect(res.words[1].status, equals(WordStatus.missing));
      expect(res.words[2].status, equals(WordStatus.correct));
    });

    test('detects Makhraj confusion between ذ and ز in substituted word', () {
      final res = RecitationEvaluator.evaluate(
        surahNumber: 1,
        ayahNumber: 7,
        canonicalAyahText: 'صِرَٰطَ ٱلَّذِينَ أَنْعَمْتَ عَلَيْهِمْ',
        spokenTranscript: 'صراط الذين أنعمت عليهم'.replaceFirst('الذين', 'الزين'),
      );
      expect(res.isAccurate, isFalse);
      final substituted = res.words.firstWhere((w) => w.status == WordStatus.substituted);
      expect(substituted.textUthmani, equals('ٱلَّذِينَ'));
      expect(substituted.advice, isNotNull);
    });

    test('TajweedWordMapper preserves Tajweed colors per word despite pause marks', () {
      const ayah = Ayah(
        number: 9,
        numberInSurah: 2,
        text: 'ذَٰلِكَ ٱلْكِتَٰبُ لَا رَيْبَ ۛ فِيهِ ۛ هُدًى لِّلْمُتَّقِينَ',
        surahNumber: 2,
        surahName: 'البقرة',
        page: 2,
        juz: 1,
        hizbQuarter: 1,
        tajweed: 'ذَ[n[ـٰ]لِكَ [h:9[ٱ]لْكِتَ[n[ـٰ]بُ لَا رَيْبَ ۛ فِيهِ ۛ هُدً[u:10[ى ل]ِّلْمُتَّق[p[ِي]نَ',
      );
      final words = TajweedWordMapper.extractWordSegments(ayah);
      // Should strip standalone pause-sign tokens (ۛ) cleanly leaving all 7 words
      expect(words.length, equals(7));
      final segs = TajweedWordMapper.resolveTokenSegments(
        tokenText: 'هُدًۭى',
        preferredWordIndex: 5,
        ayahWordSegments: words,
      );
      expect(segs.any((s) => s.rule != null), isTrue);
    });

    test('QuranWhisperService normalizes 48kHz stereo WAV cleanly to 16kHz mono PCM', () {
      const sampleRate = 48000;
      const channels = 2;
      const frames = 480; // 10ms at 48kHz -> 160 frames at 16kHz
      final dataBytes = frames * channels * 2;
      final wav = Uint8List(44 + dataBytes);
      final bd = ByteData.sublistView(wav);
      bd.setUint32(0, 0x52494646, Endian.big); // RIFF
      bd.setUint32(4, 36 + dataBytes, Endian.little);
      bd.setUint32(8, 0x57415645, Endian.big); // WAVE
      bd.setUint32(12, 0x666D7420, Endian.big); // fmt
      bd.setUint32(16, 16, Endian.little);
      bd.setUint16(20, 1, Endian.little);
      bd.setUint16(22, channels, Endian.little);
      bd.setUint32(24, sampleRate, Endian.little);
      bd.setUint32(28, sampleRate * channels * 2, Endian.little);
      bd.setUint16(32, channels * 2, Endian.little);
      bd.setUint16(34, 16, Endian.little);
      bd.setUint32(36, 0x64617461, Endian.big); // data
      bd.setUint32(40, dataBytes, Endian.little);
      for (int i = 0; i < frames; i++) {
        bd.setInt16(44 + i * 4, 1000, Endian.little);
        bd.setInt16(44 + i * 4 + 2, 1000, Endian.little);
      }

      final normalized = QuranWhisperService.normalizeWavTo16kMonoBytes(wav);
      expect(normalized, isNotNull);
      final nbd = ByteData.sublistView(normalized!);
      expect(nbd.getUint16(22, Endian.little), equals(1)); // Mono
      expect(nbd.getUint32(24, Endian.little), equals(16000)); // 16kHz
      expect(normalized.length, equals(44 + 160 * 2));
      expect(nbd.getInt16(44, Endian.little), equals(1000));
    });
  });

  group('Admin Auth, Reciter Mirrors, and Tajweed Video Library Tests', () {
    test('AdminAuthNotifier defaults to false and toggles cleanly on valid PIN/logout', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final notifier = AdminAuthNotifier();
      expect(notifier.state, isFalse);

      final wrong = await notifier.loginAsAdmin('wrong-pin');
      expect(wrong, isFalse);
      expect(notifier.state, isFalse);

      final ok = await notifier.loginAsAdmin('2026');
      expect(ok, isTrue);
      expect(notifier.state, isTrue);

      await notifier.logoutAdmin();
      expect(notifier.state, isFalse);
    });

    test('Reciter provides primary EveryAyah URL plus mirror CDN URLs for retry fallback', () {
      const reciter = Reciter(
        id: 'husary',
        name: 'الشيخ الحصري',
        riwayah: 'حفص',
        style: 'مرتل',
        audioIdentifier: 'Husary_128kbps',
        sourceName: 'EveryAyah',
        bio: '',
      );
      final candidates = reciter.getCandidateAudioUrls(2, 255, globalAyahNumber: 262);
      expect(candidates.first, equals('https://everyayah.com/data/Husary_128kbps/002255.mp3'));
      expect(candidates.length, greaterThanOrEqualTo(2));
      expect(candidates[1], contains('cdn.islamic.network/quran/audio/128/ar.husary/262.mp3'));
    });

    test('TajweedVideo.extractYoutubeId parses watch, short, shorts, and direct IDs', () {
      expect(TajweedVideo.extractYoutubeId('8f2u8m4jY2E'), equals('8f2u8m4jY2E'));
      expect(TajweedVideo.extractYoutubeId('https://youtu.be/8f2u8m4jY2E?si=abc'), equals('8f2u8m4jY2E'));
      expect(TajweedVideo.extractYoutubeId('https://www.youtube.com/watch?v=5d2U1B7lR1s&t=12s'), equals('5d2U1B7lR1s'));
      expect(TajweedVideo.extractYoutubeId('https://www.youtube.com/shorts/wN8vH4Q1p2M'), equals('wN8vH4Q1p2M'));
      expect(TajweedVideo.extractYoutubeId('not-a-valid-url'), isNull);
    });

    test('Curated tajweed_videos.json entries parse with valid 11-char YouTube IDs', () {
      final raw = File('assets/data/tajweed_videos.json').readAsStringSync();
      final decoded = jsonDecode(raw) as List<dynamic>;
      expect(decoded, isNotEmpty);
      for (final item in decoded) {
        final video = TajweedVideo.fromJson(item as Map<String, dynamic>);
        expect(video.title, isNotEmpty);
        expect(video.category, isNotEmpty);
        expect(TajweedVideo.extractYoutubeId(video.youtubeId), equals(video.youtubeId));
        expect(video.youtubeId.length, equals(11));
      }
    });

    test('EvaluationStrictness 3 levels grade progressively from words-only to full Tajweed', () {
      expect(EvaluationStrictness.values.length, equals(3));
      expect(EvaluationStrictnessInfo.fromStorageKey('beginner'), equals(EvaluationStrictness.beginner));
      expect(EvaluationStrictnessInfo.fromStorageKey('intermediate'), equals(EvaluationStrictness.intermediate));
      expect(EvaluationStrictnessInfo.fromStorageKey('advanced'), equals(EvaluationStrictness.advanced));

      // Word with wrong explicit haraka (مَالِكُ instead of مَٰلِكِ)
      const canonical = 'مَٰلِكِ يَوْمِ ٱلدِّينِ';
      const wrongHarakaSpoken = 'مَالِكُ يَوْمِ الدِّينِ';

      final beginnerRes = RecitationEvaluator.evaluate(
        surahNumber: 1,
        ayahNumber: 4,
        canonicalAyahText: canonical,
        spokenTranscript: wrongHarakaSpoken,
        strictness: EvaluationStrictness.beginner,
      );
      expect(beginnerRes.isAccurate, isTrue);
      expect(beginnerRes.strictness, equals(EvaluationStrictness.beginner));
      expect(beginnerRes.totalScore, equals(100));

      final intermediateRes = RecitationEvaluator.evaluate(
        surahNumber: 1,
        ayahNumber: 4,
        canonicalAyahText: canonical,
        spokenTranscript: wrongHarakaSpoken,
        strictness: EvaluationStrictness.intermediate,
      );
      expect(intermediateRes.status, equals(RecitationStatus.hasMistakes));
      expect(intermediateRes.words.first.status, equals(WordStatus.needsAttention));

      final advancedRes = RecitationEvaluator.evaluate(
        surahNumber: 1,
        ayahNumber: 4,
        canonicalAyahText: canonical,
        spokenTranscript: wrongHarakaSpoken,
        strictness: EvaluationStrictness.advanced,
      );
      expect(advancedRes.status, equals(RecitationStatus.hasMistakes));
      expect(advancedRes.words.first.status, equals(WordStatus.substituted));
      expect(advancedRes.totalScore, lessThan(intermediateRes.totalScore));
    });

    test('JannahNotifier persists counts and automatically resets today counter on a new calendar day', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      DateTime fakeNow = DateTime(2026, 12, 2, 10, 0);

      final notifierDay1 = JannahNotifier(
        prefs: prefs,
        nowProvider: () => fakeNow,
      );
      await notifierDay1.ready;

      final hawqala = jannahDeedsCatalog.firstWhere((d) => d.category == JannahCategory.treasure);
      final palm = jannahDeedsCatalog.firstWhere((d) => d.category == JannahCategory.palm);
      await notifierDay1.recordDeed(hawqala);
      await notifierDay1.recordDeed(hawqala);
      await notifierDay1.recordDeed(palm);

      expect(notifierDay1.state.todayTotal, equals(3));
      expect(notifierDay1.state.allTimeTotal, equals(3));
      expect(notifierDay1.state.countForCategory(JannahCategory.treasure, todayOnly: true), equals(2));
      expect(notifierDay1.state.countForCategory(JannahCategory.palm, todayOnly: true), equals(1));

      // Next day: today counters reset automatically while all-time counters stay preserved
      fakeNow = DateTime(2026, 12, 3, 8, 30);
      final notifierDay2 = JannahNotifier(
        prefs: prefs,
        nowProvider: () => fakeNow,
      );
      await notifierDay2.ready;

      expect(notifierDay2.state.todayTotal, equals(0));
      expect(notifierDay2.state.allTimeTotal, equals(3));
      expect(notifierDay2.state.countForCategory(JannahCategory.treasure, todayOnly: true), equals(0));
      expect(notifierDay2.state.countForCategory(JannahCategory.treasure, todayOnly: false), equals(2));
      expect(notifierDay2.state.countForCategory(JannahCategory.palm, todayOnly: false), equals(1));
    });
  });
}
