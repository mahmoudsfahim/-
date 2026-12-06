import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CachedAyahTajweedBundle {
  final int surahNumber;
  final int ayahNumber;
  final String? alQuranTajweedMarkup;
  final String? quranComAudioUrl;
  final String? quranComTafsir;
  final DateTime cachedAt;

  const CachedAyahTajweedBundle({
    required this.surahNumber,
    required this.ayahNumber,
    this.alQuranTajweedMarkup,
    this.quranComAudioUrl,
    this.quranComTafsir,
    required this.cachedAt,
  });

  Map<String, dynamic> toJson() => {
        'surahNumber': surahNumber,
        'ayahNumber': ayahNumber,
        'alQuranTajweedMarkup': alQuranTajweedMarkup,
        'quranComAudioUrl': quranComAudioUrl,
        'quranComTafsir': quranComTafsir,
        'cachedAt': cachedAt.toIso8601String(),
      };

  factory CachedAyahTajweedBundle.fromJson(Map<String, dynamic> json) {
    return CachedAyahTajweedBundle(
      surahNumber: json['surahNumber'] as int? ?? 1,
      ayahNumber: json['ayahNumber'] as int? ?? 1,
      alQuranTajweedMarkup: json['alQuranTajweedMarkup'] as String?,
      quranComAudioUrl: json['quranComAudioUrl'] as String?,
      quranComTafsir: json['quranComTafsir'] as String?,
      cachedAt: DateTime.tryParse(json['cachedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// خدمة تكامل API القرآن والتجويد:
/// - AlQuran Cloud API (`quran-tajweed`) لترميز أحكام التجويد الملون للآيات والصفحات
/// - Quran.com API v4 لبيانات الآية والتلاوة الصوتية والتفسير الميسّر
/// مع التخزين المحلي الدائم (`SharedPreferences`) للعمل بسلاسة دون إنترنت بعد أول تحميل.
class QuranTajweedApiService {
  final Dio _dio;

  QuranTajweedApiService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 18),
              ),
            );

  static String _ayahCacheKey(int surah, int ayah) =>
      'jood_tajweed_api_ayah_${surah}_$ayah';
  static String _pageCacheKey(int page) =>
      'jood_tajweed_api_page_$page';

  /// جلب آية بترميز التجويد من الكاش المحلي أو من AlQuran Cloud API + Quran.com API v4
  Future<CachedAyahTajweedBundle?> getAyahTajweedBundle(
    int surahNumber,
    int ayahNumber, {
    bool forceRefresh = false,
  }) async {
    final key = _ayahCacheKey(surahNumber, ayahNumber);
    if (!forceRefresh) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final cached = prefs.getString(key);
        if (cached != null && cached.isNotEmpty) {
          return CachedAyahTajweedBundle.fromJson(
            jsonDecode(cached) as Map<String, dynamic>,
          );
        }
      } catch (_) {}
    }

    String? tajweedText;
    String? audioUrl;
    String? tafsirText;

    // 1. AlQuran Cloud API: quran-tajweed edition
    try {
      final res = await _dio.get(
        'https://api.alquran.cloud/v1/ayah/$surahNumber:$ayahNumber/quran-tajweed',
      );
      if (res.statusCode == 200 && res.data is Map) {
        final data = res.data['data'];
        if (data is Map) {
          tajweedText = data['text'] as String?;
        }
      }
    } catch (e) {
      debugPrint('AlQuran Cloud ayah-tajweed fetch skipped: $e');
    }

    // 2. Quran.com API v4: verse metadata, audio, tafsir
    try {
      final res = await _dio.get(
        'https://api.quran.com/api/v4/verses/by_key/$surahNumber:$ayahNumber',
        queryParameters: {
          'language': 'ar',
          'words': 'true',
          'tafsirs': '16',
          'audio': '7',
        },
      );
      if (res.statusCode == 200 && res.data is Map) {
        final verse = res.data['verse'];
        if (verse is Map) {
          final audioMap = verse['audio'];
          if (audioMap is Map && audioMap['url'] is String) {
            final rawUrl = audioMap['url'] as String;
            audioUrl = rawUrl.startsWith('http')
                ? rawUrl
                : 'https://verses.quran.com/$rawUrl';
          }
          final tafsirs = verse['tafsirs'] as List<dynamic>?;
          if (tafsirs != null && tafsirs.isNotEmpty && tafsirs.first is Map) {
            final rawHtml = (tafsirs.first as Map)['text'] as String? ?? '';
            tafsirText = rawHtml.replaceAll(RegExp(r'<[^>]*>'), '').trim();
          }
        }
      }
    } catch (e) {
      debugPrint('Quran.com v4 verse metadata fetch skipped: $e');
    }

    if (tajweedText == null && audioUrl == null && tafsirText == null) {
      return null;
    }

    final bundle = CachedAyahTajweedBundle(
      surahNumber: surahNumber,
      ayahNumber: ayahNumber,
      alQuranTajweedMarkup: tajweedText,
      quranComAudioUrl: audioUrl,
      quranComTafsir: tafsirText,
      cachedAt: DateTime.now(),
    );

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(bundle.toJson()));
    } catch (_) {}

    return bundle;
  }

  /// جلب صفحة كاملة من AlQuran Cloud (`quran-tajweed`) مع التخزين المحلي للعمل أوفلاين
  Future<Map<String, String>> getPageTajweedMarkups(int pageNumber) async {
    final key = _pageCacheKey(pageNumber);
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(key);
      if (cached != null && cached.isNotEmpty) {
        final decoded = jsonDecode(cached) as Map<String, dynamic>;
        return decoded.map((k, v) => MapEntry(k, v.toString()));
      }
    } catch (_) {}

    try {
      final res = await _dio.get(
        'https://api.alquran.cloud/v1/page/$pageNumber/quran-tajweed',
      );
      if (res.statusCode == 200 && res.data is Map) {
        final ayahs = (res.data['data']?['ayahs'] as List<dynamic>?) ?? [];
        final Map<String, String> result = {};
        for (final item in ayahs) {
          if (item is Map) {
            final s = item['surah']?['number'] as int?;
            final a = item['numberInSurah'] as int?;
            final text = item['text'] as String?;
            if (s != null && a != null && text != null && text.isNotEmpty) {
              result['$s:$a'] = text;
            }
          }
        }
        if (result.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(key, jsonEncode(result));
        }
        return result;
      }
    } catch (e) {
      debugPrint('AlQuran Cloud page-tajweed fetch failed: $e');
    }
    return const {};
  }
}

final quranTajweedApiProvider = Provider<QuranTajweedApiService>((ref) {
  return QuranTajweedApiService();
});
