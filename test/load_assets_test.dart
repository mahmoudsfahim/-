import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:jood_flutter/features/mushaf/domain/models/ayah.dart';
import 'package:jood_flutter/features/tajweed/domain/models/tajweed_rule.dart';

void main() {
  test('test quran_uthmani.json parsing and page distribution', () {
    final file = File('assets/data/quran_uthmani.json');
    expect(file.existsSync(), isTrue);
    final jsonMap = jsonDecode(file.readAsStringSync());
    final rawSurahs = (jsonMap['data']?['surahs'] ?? jsonMap['surahs']) as List<dynamic>;
    expect(rawSurahs.length, 114);

    final Map<int, List<Ayah>> pagesMap = {};
    int totalAyahs = 0;

    for (final s in rawSurahs) {
      final sNum = s['number'] as int;
      final sName = (s['name'] as String? ?? '').replaceAll('سُورَةُ ', '').trim();
      final ayahsList = s['ayahs'] as List<dynamic>? ?? [];
      for (final a in ayahsList) {
        totalAyahs++;
        final pageNum = a['page'] as int? ?? 1;
        final ayah = Ayah(
          number: a['number'] as int? ?? 0,
          numberInSurah: a['numberInSurah'] as int? ?? 0,
          text: a['text'] as String? ?? '',
          surahNumber: sNum,
          surahName: sName,
          page: pageNum,
          juz: a['juz'] as int? ?? 1,
          hizbQuarter: a['hizbQuarter'] as int? ?? 1,
          sajda: a['sajda'] is bool ? a['sajda'] as bool : (a['sajda'] != null && a['sajda'] != false),
        );
        pagesMap.putIfAbsent(pageNum, () => []).add(ayah);
      }
    }

    expect(totalAyahs, 6236);
    expect(pagesMap.length, 604);
    for (int p = 1; p <= 604; p++) {
      expect(pagesMap.containsKey(p), isTrue, reason: 'Missing page $p');
      expect(pagesMap[p]!.isNotEmpty, isTrue, reason: 'Empty page $p');
    }
  });

  test('test tajweed_rules.json with model', () {
    final file = File('assets/data/tajweed_rules.json');
    final list = jsonDecode(file.readAsStringSync()) as List<dynamic>;
    final rules = list.map((e) => TajweedRule.fromJson(e as Map<String, dynamic>)).toList();
    expect(rules.length, 25);
    for (final r in rules) {
      expect(r.id.isNotEmpty, isTrue);
      expect(r.name.isNotEmpty, isTrue);
    }
  });
}
