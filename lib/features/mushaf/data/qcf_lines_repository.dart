import 'dart:convert';
import 'dart:io' show gzip;
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Represents a single word or end-of-ayah glyph token on a QCF V4 Madinah Mushaf page.
class QcfLineToken {
  final String ayahKey; // e.g. "58:1"
  final int wordIndex; // 0..N-1 for word, -1 for end-of-ayah rosette
  final String codeV2;

  const QcfLineToken({
    required this.ayahKey,
    required this.wordIndex,
    required this.codeV2,
  });

  bool get isEndMarker => wordIndex < 0;
}

/// Loads per-page QCF V4 glyph mappings (`code_v2` + exact 15-line placement) from
/// the lightweight gzip-compressed bundled index, falling back cleanly if unavailable.
class QcfLinesRepository {
  static Map<int, Map<int, List<QcfLineToken>>>? _cache;
  static Future<Map<int, Map<int, List<QcfLineToken>>>>? _loadingFuture;
  final Map<int, Map<int, List<QcfLineToken>>> _remoteFallbackCache = {};

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 20),
      headers: const {
        'User-Agent': 'JoodQuranApp/1.0',
        'Accept': 'application/json',
      },
    ),
  );

  Future<Map<int, Map<int, List<QcfLineToken>>>> _loadAll() async {
    if (_cache != null) return _cache!;
    _loadingFuture ??= _parseAsset();
    try {
      _cache = await _loadingFuture!;
      return _cache!;
    } catch (_) {
      _loadingFuture = null;
      return const {};
    }
  }

  Future<Map<int, Map<int, List<QcfLineToken>>>> _parseAsset() async {
    final byteData = await rootBundle.load('assets/data/qcf_v4_lines.json.gz');
    final gzBytes = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
    final jsonText = utf8.decode(gzip.decode(gzBytes));
    final decoded = json.decode(jsonText) as Map<String, dynamic>;
    final Map<int, Map<int, List<QcfLineToken>>> pages = {};

    decoded.forEach((pageKey, linesMapRaw) {
      final pageNum = int.tryParse(pageKey);
      if (pageNum == null || linesMapRaw is! Map<String, dynamic>) return;

      final Map<int, List<QcfLineToken>> pageLines = {};
      linesMapRaw.forEach((lineKey, tokensRaw) {
        final lineNum = int.tryParse(lineKey);
        if (lineNum == null || tokensRaw is! List) return;

        final List<QcfLineToken> tokens = [];
        for (final item in tokensRaw) {
          if (item is List && item.length >= 3) {
            tokens.add(
              QcfLineToken(
                ayahKey: item[0].toString(),
                wordIndex: (item[1] as num).toInt(),
                codeV2: item[2].toString(),
              ),
            );
          }
        }
        pageLines[lineNum] = tokens;
      });
      pages[pageNum] = pageLines;
    });

    return pages;
  }

  /// Returns QCF V4 tokens grouped by line number (`1..15`) for [pageNumber].
  Future<Map<int, List<QcfLineToken>>> getPageLines(
    int pageNumber, {
    bool allowRemoteFallback = false,
  }) async {
    final all = await _loadAll();
    final local = all[pageNumber];
    if (local != null && local.isNotEmpty) return local;

    final remoteCached = _remoteFallbackCache[pageNumber];
    if (remoteCached != null && remoteCached.isNotEmpty) return remoteCached;

    if (!allowRemoteFallback) return const {};
    return _fetchPageFromApi(pageNumber);
  }

  Future<Map<int, List<QcfLineToken>>> _fetchPageFromApi(int pageNumber) async {
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        'https://api.quran.com/api/v4/verses/by_page/$pageNumber',
        queryParameters: const {
          'words': 'true',
          'word_fields': 'code_v2,line_number,char_type_name',
          'per_page': 50,
        },
      );
      final verses = resp.data?['verses'];
      if (verses is! List) return const {};

      final Map<int, List<QcfLineToken>> lines = {};
      for (final verse in verses) {
        if (verse is! Map<String, dynamic>) continue;
        final vKey = verse['verse_key']?.toString() ?? '';
        final words = verse['words'];
        if (words is! List) continue;

        int wIdx = 0;
        for (final w in words) {
          if (w is! Map<String, dynamic>) continue;
          final ln = (w['line_number'] as num?)?.toInt();
          if (ln == null) continue;
          final isEnd = w['char_type_name'] == 'end';
          final idx = isEnd ? -1 : wIdx++;
          final code = (w['code_v2'] ?? w['text'] ?? '').toString();
          lines.putIfAbsent(ln, () => []).add(
                QcfLineToken(ayahKey: vKey, wordIndex: idx, codeV2: code),
              );
        }
      }
      if (lines.isNotEmpty) {
        _remoteFallbackCache[pageNumber] = lines;
      }
      return lines;
    } catch (_) {
      return const {};
    }
  }
}

final qcfLinesRepositoryProvider = Provider<QcfLinesRepository>((ref) {
  return QcfLinesRepository();
});

const String qcfSurahWordPrefixGlyph = '\uE000';

/// Returns only the Surah name glyph (without "سُورَةُ") in `SurahNames` font.
String qcfSurahTitleOnlyGlyph(int surahNumber) {
  final clamped = surahNumber.clamp(1, 114);
  final bcdHex = int.parse('E${clamped.toString().padLeft(3, '0')}', radix: 16);
  return String.fromCharCode(bcdHex);
}

/// Returns the KFGQPC `SurahNames` glyph sequence for [surahNumber] (`1..114`),
/// combining the ornate `سُورَةُ` prefix (`\uE000`) with the BCD-coded surah glyph.
String qcfSurahNameGlyph(int surahNumber) {
  return '$qcfSurahWordPrefixGlyph${qcfSurahTitleOnlyGlyph(surahNumber)}';
}
