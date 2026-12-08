import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/tajweed_parser.dart';
import '../domain/models/ayah.dart';
import 'quran_repository.dart';

class MushafLineToken {
  final String ayahKey; // e.g. "5:3"
  final int wordIndex; // 0..N-1 for word, -1 for end-of-ayah marker
  final String text;

  const MushafLineToken({
    required this.ayahKey,
    required this.wordIndex,
    required this.text,
  });

  bool get isEndMarker => wordIndex < 0;
}

class MushafLinesRepository {
  static Map<int, Map<int, List<MushafLineToken>>>? _cache;
  static Future<Map<int, Map<int, List<MushafLineToken>>>>? _loadingFuture;

  Future<Map<int, Map<int, List<MushafLineToken>>>> _loadAll() async {
    if (_cache != null) return _cache!;
    if (_loadingFuture != null) return _loadingFuture!;

    _loadingFuture = _parseAsset();
    _cache = await _loadingFuture!;
    return _cache!;
  }

  Future<Map<int, Map<int, List<MushafLineToken>>>> _parseAsset() async {
    final raw = await rootBundle.loadString('assets/data/mushaf_lines.json');
    final decoded = json.decode(raw) as Map<String, dynamic>;
    final Map<int, Map<int, List<MushafLineToken>>> pages = {};

    decoded.forEach((pageKey, linesMapRaw) {
      final pageNum = int.tryParse(pageKey);
      if (pageNum == null || linesMapRaw is! Map<String, dynamic>) return;

      final Map<int, List<MushafLineToken>> pageLines = {};
      linesMapRaw.forEach((lineKey, tokensRaw) {
        final lineNum = int.tryParse(lineKey);
        if (lineNum == null || tokensRaw is! List) return;

        final List<MushafLineToken> tokens = [];
        for (final item in tokensRaw) {
          if (item is List && item.length >= 3) {
            tokens.add(
              MushafLineToken(
                ayahKey: item[0].toString(),
                wordIndex: (item[1] as num).toInt(),
                text: TajweedParser.sanitizeUthmaniGlyphs(item[2].toString()),
              ),
            );
          }
        }
        // Enforce strict ascending order: surah -> ayah -> wordIndex (end marker last)
        tokens.sort((a, b) {
          final aParts = a.ayahKey.split(':');
          final bParts = b.ayahKey.split(':');
          final aSurah = int.tryParse(aParts.first) ?? 0;
          final bSurah = int.tryParse(bParts.first) ?? 0;
          if (aSurah != bSurah) return aSurah.compareTo(bSurah);
          final aAyah = aParts.length > 1 ? (int.tryParse(aParts[1]) ?? 0) : 0;
          final bAyah = bParts.length > 1 ? (int.tryParse(bParts[1]) ?? 0) : 0;
          if (aAyah != bAyah) return aAyah.compareTo(bAyah);
          final aIdx = a.isEndMarker ? 999999 : a.wordIndex;
          final bIdx = b.isEndMarker ? 999999 : b.wordIndex;
          return aIdx.compareTo(bIdx);
        });
        pageLines[lineNum] = tokens;
      });
      pages[pageNum] = pageLines;
    });

    return pages;
  }

  Future<Map<int, List<MushafLineToken>>> getPageLines(int pageNumber) async {
    final all = await _loadAll();
    return all[pageNumber] ?? const {};
  }
}

final mushafLinesRepositoryProvider = Provider<MushafLinesRepository>((ref) {
  return MushafLinesRepository();
});

/// Helper to align TajweedParser colored segments from quran.db onto individual
/// words in the 15-line Madinah Mushaf layout.
class TajweedWordMapper {
  static final RegExp _stopOnlyPattern = RegExp(r'^[\u06D6-\u06ED\s]+$');

  /// Splits [ayah.tajweed] into per-word lists of [TajweedSegment].
  static List<List<TajweedSegment>> extractWordSegments(Ayah ayah) {
    final markup = ayah.tajweed;
    if (markup == null || markup.isEmpty) return const [];

    final parsed = TajweedParser.parse(markup);
    final List<List<TajweedSegment>> words = [];
    List<TajweedSegment> current = [];

    for (final seg in parsed) {
      final text = seg.text;
      if (text.isEmpty) continue;

      final parts = text.split(' ');
      for (int i = 0; i < parts.length; i++) {
        final part = parts[i];
        if (part.isNotEmpty) {
          current.add(TajweedSegment(text: part, ruleCode: seg.ruleCode, rule: seg.rule));
        }
        if (i < parts.length - 1 && current.isNotEmpty) {
          final plain = current.map((s) => s.text).join();
          if (!_stopOnlyPattern.hasMatch(plain)) {
            words.add(current);
          }
          current = [];
        }
      }
    }

    if (current.isNotEmpty) {
      final plain = current.map((s) => s.text).join();
      if (!_stopOnlyPattern.hasMatch(plain)) {
        words.add(current);
      }
    }

    // Strip the 4 Basmalah words if Ayah 1 of non-Fatihah/non-Tawbah kept them in markup
    if (ayah.surahNumber != 1 &&
        ayah.surahNumber != 9 &&
        ayah.numberInSurah == 1 &&
        words.length > 4) {
      final firstPlain = QuranRepository.normalizeArabic(
        words.first.map((s) => s.text).join(),
      );
      if (firstPlain.contains('بسم')) {
        return words.sublist(4);
      }
    }

    return words;
  }

  /// Resolves the TajweedSegments matching [tokenText] using wordIndex cursor
  /// or normalized Arabic matching, gracefully falling back to plain text.
  static final RegExp _trailingStopPattern = RegExp(r'[\s\u200C\u06D6-\u06ED]+$');

  static List<TajweedSegment> resolveTokenSegments({
    required String tokenText,
    required int preferredWordIndex,
    required List<List<TajweedSegment>> ayahWordSegments,
  }) {
    final safeTokenText = TajweedParser.sanitizeUthmaniGlyphs(tokenText);
    if (ayahWordSegments.isEmpty) {
      return [TajweedSegment(text: safeTokenText)];
    }

    final strippedTarget = safeTokenText.replaceAll(_trailingStopPattern, '');
    final targetNorm = QuranRepository.normalizeUthmaniExpanded(strippedTarget);
    final candidates = <int>[
      preferredWordIndex,
      preferredWordIndex - 1,
      preferredWordIndex + 1,
      preferredWordIndex - 2,
      preferredWordIndex + 2,
      preferredWordIndex - 3,
      preferredWordIndex + 3,
    ];

    for (final idx in candidates) {
      if (idx < 0 || idx >= ayahWordSegments.length) continue;
      final candidateText = ayahWordSegments[idx]
          .map((s) => s.text)
          .join()
          .replaceAll(_trailingStopPattern, '');
      final candNorm = QuranRepository.normalizeUthmaniExpanded(candidateText);
      if (candNorm == targetNorm) {
        return ayahWordSegments[idx];
      }
    }

    return [TajweedSegment(text: safeTokenText)];
  }
}
