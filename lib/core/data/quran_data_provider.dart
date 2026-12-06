import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/quran/domain/models/surah.dart';
import '../../features/audio/domain/models/reciter.dart';
import '../../features/tajweed/domain/models/tajweed_rule.dart';

class QuranDataState {
  final List<Surah> surahs;
  final List<Juz> juzList;
  final List<Reciter> reciters;
  final List<TajweedRule> tajweedRules;
  final bool isLoaded;
  final bool isLoading;
  final String? errorMessage;

  const QuranDataState({
    this.surahs = const [],
    this.juzList = const [],
    this.reciters = const [],
    this.tajweedRules = const [],
    this.isLoaded = false,
    this.isLoading = false,
    this.errorMessage,
  });

  QuranDataState copyWith({
    List<Surah>? surahs,
    List<Juz>? juzList,
    List<Reciter>? reciters,
    List<TajweedRule>? tajweedRules,
    bool? isLoaded,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return QuranDataState(
      surahs: surahs ?? this.surahs,
      juzList: juzList ?? this.juzList,
      reciters: reciters ?? this.reciters,
      tajweedRules: tajweedRules ?? this.tajweedRules,
      isLoaded: isLoaded ?? this.isLoaded,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  Surah? getSurahByNumber(int number) {
    try {
      return surahs.firstWhere((s) => s.number == number);
    } catch (_) {
      return null;
    }
  }

  Reciter? getReciterById(String id) {
    try {
      return reciters.firstWhere((r) => r.id == id);
    } catch (_) {
      return reciters.isNotEmpty ? reciters.first : null;
    }
  }
}

class QuranDataNotifier extends StateNotifier<QuranDataState> {
  QuranDataNotifier() : super(const QuranDataState(isLoading: true)) {
    loadAll();
  }

  /// Creates an immediately populated notifier (useful for deterministic widget tests).
  QuranDataNotifier.seeded(super.initialState);

  Future<void> loadAll() async {
    state = state.copyWith(isLoading: true, clearError: true);

    List<Surah> parsedSurahs = [];
    List<Juz> parsedJuz = [];
    List<Reciter> parsedReciters = [];
    List<TajweedRule> parsedTajweed = [];

    try {
      // 1. Load Surahs
      try {
        final surahsJson = await rootBundle.loadString('assets/data/surahs.json');
        final List<dynamic> surahsList = jsonDecode(surahsJson);
        parsedSurahs = surahsList.map((e) => Surah.fromJson(e as Map<String, dynamic>)).toList();
      } catch (e, stack) {
        debugPrint('QuranDataNotifier - Error loading surahs.json: $e\n$stack');
        // Fallback: extract surahs from quran_uthmani.json if available
        try {
          final uthmaniJson = await rootBundle.loadString('assets/data/quran_uthmani.json');
          final uthmaniData = jsonDecode(uthmaniJson);
          final List<dynamic> rawSurahs = (uthmaniData['data']?['surahs'] ?? uthmaniData['surahs']) as List<dynamic>? ?? [];
          parsedSurahs = rawSurahs.map((s) {
            final ayahs = (s['ayahs'] as List<dynamic>?) ?? [];
            final firstAyah = ayahs.isNotEmpty ? ayahs.first : null;
            return Surah(
              number: s['number'] as int,
              name: (s['name'] as String? ?? '').replaceAll('سُورَةُ ', '').trim(),
              transliteration: s['englishName'] as String? ?? '',
              englishName: s['englishNameTranslation'] as String? ?? '',
              revelationType: (s['revelationType'] == 'Meccan' || s['revelationType'] == 'مكية') ? 'مكية' : 'مدنية',
              numberOfAyahs: ayahs.isNotEmpty ? ayahs.length : (s['numberOfAyahs'] as int? ?? 0),
              juzNumber: firstAyah != null ? (firstAyah['juz'] as int? ?? 1) : 1,
              pageNumber: firstAyah != null ? (firstAyah['page'] as int? ?? 1) : 1,
              bismillahPre: s['number'] != 1 && s['number'] != 9,
            );
          }).toList();
        } catch (fbErr, fbStack) {
          debugPrint('QuranDataNotifier - Fallback surahs from uthmani failed: $fbErr\n$fbStack');
        }
      }

      // 2. Load Juz list
      try {
        final juzJson = await rootBundle.loadString('assets/data/juz.json');
        final List<dynamic> juzListRaw = jsonDecode(juzJson);
        parsedJuz = juzListRaw.map((e) => Juz.fromJson(e as Map<String, dynamic>)).toList();
      } catch (e, stack) {
        debugPrint('QuranDataNotifier - Error loading juz.json: $e\n$stack');
        if (parsedJuz.isEmpty) {
          parsedJuz = List.generate(
            30,
            (i) => Juz(
              number: i + 1,
              name: 'الجزء ${i + 1}',
              startPage: (i * 20) + 1,
              startAyahDesc: '',
            ),
          );
        }
      }

      // 3. Load Reciters
      try {
        final recitersJson = await rootBundle.loadString('assets/data/reciters.json');
        final List<dynamic> recitersList = jsonDecode(recitersJson);
        parsedReciters = recitersList.map((e) => Reciter.fromJson(e as Map<String, dynamic>)).toList();
      } catch (e, stack) {
        debugPrint('QuranDataNotifier - Error loading reciters.json: $e\n$stack');
      }

      // 4. Load Tajweed rules
      try {
        final tajweedJson = await rootBundle.loadString('assets/data/tajweed_rules.json');
        final List<dynamic> tajweedList = jsonDecode(tajweedJson);
        parsedTajweed = tajweedList.map((e) => TajweedRule.fromJson(e as Map<String, dynamic>)).toList();
      } catch (e, stack) {
        debugPrint('QuranDataNotifier - Error loading tajweed_rules.json: $e\n$stack');
      }

      if (parsedSurahs.isEmpty) {
        throw Exception('لم يتم العثور على أي سور في بيانات المصحف');
      }

      state = state.copyWith(
        surahs: parsedSurahs,
        juzList: parsedJuz,
        reciters: parsedReciters,
        tajweedRules: parsedTajweed,
        isLoaded: true,
        isLoading: false,
        clearError: true,
      );
    } catch (e, stackTrace) {
      debugPrint('QuranDataNotifier critical error in loadAll(): $e\n$stackTrace');
      state = state.copyWith(
        isLoaded: parsedSurahs.isNotEmpty,
        surahs: parsedSurahs,
        juzList: parsedJuz,
        reciters: parsedReciters,
        tajweedRules: parsedTajweed,
        isLoading: false,
        errorMessage: 'تعذر قراءة بيانات المصحف الشريف المحلية: $e',
      );
    }
  }

  Surah? getSurahByNumber(int number) {
    try {
      return state.surahs.firstWhere((s) => s.number == number);
    } catch (_) {
      return null;
    }
  }

  Reciter? getReciterById(String id) {
    try {
      return state.reciters.firstWhere((r) => r.id == id);
    } catch (_) {
      return state.reciters.isNotEmpty ? state.reciters.first : null;
    }
  }
}

final quranDataProvider =
    StateNotifierProvider<QuranDataNotifier, QuranDataState>((ref) {
  return QuranDataNotifier();
});
