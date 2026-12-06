import 'dart:math';
import '../../../core/utils/tajweed_parser.dart';
import '../../mushaf/data/quran_repository.dart';
import '../domain/models/evaluation_models.dart';

class RecitationEvaluator {
  /// Standard Arabic letter normalization for matching spoken transcript with Uthmani text
  static String normalizeArabic(String input) {
    return QuranRepository.normalizeArabic(input);
  }

  /// Expanded Uthmani normalization (handles dagger Alif e.g. مَٰلِكِ -> مالك, ٱلْكِتَٰبُ -> الكتاب)
  static String normalizeExpanded(String input) {
    return QuranRepository.normalizeUthmaniExpanded(input);
  }

  /// Strip Quranic stop signs / pause marks before word splitting
  static List<String> _tokenize(String text) {
    final cleaned = text
        .replaceAll(RegExp(r'[\u06D6-\u06ED\ufeff۞۝۩]'), ' ')
        .trim();
    return cleaned
        .split(RegExp(r'\s+'))
        .map((w) => w.trim())
        .where((w) => w.isNotEmpty && normalizeArabic(w).isNotEmpty)
        .toList();
  }

  static bool _wordsMatch(String canonicalWord, String spokenWord) {
    final cPlain = normalizeArabic(canonicalWord);
    final cExp = normalizeExpanded(canonicalWord);
    final sPlain = normalizeArabic(spokenWord);
    final sExp = normalizeExpanded(spokenWord);
    if (cPlain.isEmpty || sPlain.isEmpty) return false;
    return cPlain == sPlain || cExp == sPlain || cPlain == sExp || cExp == sExp;
  }

  static int _levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final dp = List.generate(
      a.length + 1,
      (i) => List<int>.filled(b.length + 1, 0),
    );
    for (int i = 0; i <= a.length; i++) {
      dp[i][0] = i;
    }
    for (int j = 0; j <= b.length; j++) {
      dp[0][j] = j;
    }
    for (int i = 1; i <= a.length; i++) {
      for (int j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        dp[i][j] = min(
          min(dp[i - 1][j] + 1, dp[i][j - 1] + 1),
          dp[i - 1][j - 1] + cost,
        );
      }
    }
    return dp[a.length][b.length];
  }

  static double _similarity(String canonicalWord, String spokenWord) {
    final c1 = normalizeExpanded(canonicalWord);
    final c2 = normalizeArabic(canonicalWord);
    final s = normalizeExpanded(spokenWord);
    if (c1 == s || c2 == s) return 1.0;

    final d1 = _levenshtein(c1, s);
    final d2 = _levenshtein(c2, s);
    final bestDist = min(d1, d2);
    final maxLen = max(max(c1.length, c2.length), s.length);
    if (maxLen == 0) return 0.0;
    return (1.0 - (bestDist / maxLen)).clamp(0.0, 1.0);
  }

  /// Detect common Arabic Makharij confusions (ذ/ز، ث/س، ض/ظ، ص/س، ق/ك، ح/ه، ع/أ، ط/ت)
  static String? _detectMakhrajConfusion(String expected, String spoken) {
    final exp = normalizeExpanded(expected);
    final spk = normalizeExpanded(spoken);
    const pairs = [
      ('ذ', 'ز', 'مخرج حرف الذال اللثوي', 'أخرج طرف اللسان عند الثنايا العليا لنطق الذال بدلاً من الزاي.'),
      ('ث', 'س', 'مخرج حرف الثاء اللثوي', 'أخرج طرف اللسان عند أطراف الثنايا العليا لئلا تنقلب الثاء سيناً.'),
      ('ظ', 'ز', 'مخرج حرف الظاء اللثوي', 'أخرج طرف اللسان مع استعلاء أقصاه لنطق الظاء المفخمة.'),
      ('ض', 'د', 'مخرج واستطالة الضاد', 'أطبق حافة اللسان على الأضراس العليا مع الاستطالة بدلاً من الدال.'),
      ('ض', 'ظ', 'الفرق بين الضاد والظاء', 'الضاد من حافة اللسان مع الأضراس بدون إخراج طرف اللسان، أما الظاء فلثوية.'),
      ('ص', 'س', 'تفخيم وإطباق الصاد', 'استعلِ بأقصى اللسان وأطبق لتفخيم الصاد بدلاً من السين المرققة.'),
      ('ط', 'ت', 'تفخيم وإطباق الطاء', 'فخّم الطاء وأطبق اللسان دون همس مفرط يحولها لتاء.'),
      ('ق', 'ك', 'مخرج القاف والكاف', 'أخرج القاف من أقصى اللسان مع الحنك اللحمي مع التفخيم.'),
      ('ح', 'ه', 'مخرج الحاء الحلقية', 'أخرج الحاء من وسط الحلق بصفاء دون تحويلها لهاء.'),
    ];

    for (final p in pairs) {
      if ((exp.contains(p.$1) && spk.contains(p.$2)) ||
          (exp.contains(p.$2) && spk.contains(p.$1))) {
        return '${p.$3}: ${p.$4}';
      }
    }
    return null;
  }

  /// Extract ordered `(baseLetter, primaryVowel)` pairs for words carrying explicit Arabic vowels.
  static List<(String, String?)> _extractLetterVowels(String word) {
    final normalized = word
        .replaceAll('ٱ', 'ا')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll(RegExp(r'[\u06D6-\u06ED\u0640\u0670]'), '');
    final List<(String, String?)> pairs = [];
    for (int idx = 0; idx < normalized.length; idx++) {
      final ch = normalized[idx];
      final code = ch.codeUnitAt(0);
      final isDiacritic = (code >= 0x064B && code <= 0x065F);
      if (isDiacritic) {
        if (pairs.isNotEmpty &&
            (code == 0x064B ||
                code == 0x064C ||
                code == 0x064D ||
                code == 0x064E ||
                code == 0x064F ||
                code == 0x0650 ||
                code == 0x0652)) {
          final last = pairs.last;
          if (last.$2 == null) {
            pairs[pairs.length - 1] = (last.$1, ch);
          }
        }
      } else if (code >= 0x0621 && code <= 0x064A) {
        pairs.add((ch, null));
      }
    }
    return pairs;
  }

  /// Returns true when the spoken word explicitly carries Arabic harakat that conflict with canonical.
  static bool _hasExplicitTashkeelMismatch(String canonicalWord, String spokenWord) {
    if (!RegExp(r'[\u064B-\u0650\u0652]').hasMatch(spokenWord)) {
      return false;
    }
    final canPairs = _extractLetterVowels(canonicalWord);
    final spkPairs = _extractLetterVowels(spokenWord);
    int i = 0;
    int j = 0;
    while (i < canPairs.length && j < spkPairs.length) {
      if (canPairs[i].$1 == spkPairs[j].$1) {
        final cv = canPairs[i].$2;
        final sv = spkPairs[j].$2;
        if (cv != null && sv != null && cv != sv) {
          return true;
        }
        i++;
        j++;
      } else if (spkPairs[j].$1 == 'ا' && canPairs[i].$1 != 'ا') {
        j++;
      } else if (canPairs[i].$1 == 'ا' && spkPairs[j].$1 != 'ا') {
        i++;
      } else {
        i++;
        j++;
      }
    }
    return false;
  }

  /// Evaluate user recitation via Needleman-Wunsch sequence alignment + real Tajweed metadata
  static RecitationEvaluationResult evaluate({
    required int surahNumber,
    required int ayahNumber,
    required String canonicalAyahText,
    required String spokenTranscript,
    String? tajweedMarkup,
    EvaluationStrictness strictness = EvaluationStrictness.advanced,
  }) {
    final canonicalWords = _tokenize(canonicalAyahText);
    final spokenWords = _tokenize(spokenTranscript);

    // Extract scholarly Tajweed spots from quran.db markup if provided
    final extractedSpots = (tajweedMarkup != null && tajweedMarkup.isNotEmpty)
        ? TajweedParser.extractWordRules(tajweedMarkup)
        : const <ExtractedTajweedSpot>[];

    // Map normalized canonical word -> primary Tajweed rule info
    final Map<String, ExtractedTajweedSpot> ruleByWord = {};
    for (final spot in extractedSpots) {
      ruleByWord.putIfAbsent(normalizeArabic(spot.word), () => spot);
    }

    // 1. Guard: Empty or unintelligible transcript -> Honest unclearAudio (NEVER fake success!)
    if (spokenWords.isEmpty) {
      return RecitationEvaluationResult(
        surahNumber: surahNumber,
        ayahNumber: ayahNumber,
        ayahText: canonicalAyahText,
        words: canonicalWords
            .asMap()
            .entries
            .map(
              (e) => EvaluatedWord(
                index: e.key,
                textUthmani: e.value,
                textClean: normalizeArabic(e.value),
                status: WordStatus.missing,
                correction: e.value,
                ruleTitle: 'لم يُسمع صوت واضح',
                ruleCategory: 'جودة الصوت',
                advice: 'تحدث بصوت واضح بالقرب من الميكروفون ثم أعد التسميع.',
              ),
            )
            .toList(),
        totalScore: 0,
        memorizationScore: 0,
        pronunciationScore: 0,
        tajweedScore: 0,
        correctWordsCount: 0,
        totalWordsCount: canonicalWords.length,
        tajweedNotes: const [
          'لم يلتقط الميكروفون كلمات واضحة من الآية. تأكد من هدوء المكان ومنح إذن الميكروفون.',
        ],
        summaryFeedback: 'لم يتم التعرف على تلاوة الآية في التسجيل. حاول التلاوة بصوت أوضح وأقرب للميكروفون.',
        isAccurate: false,
        status: RecitationStatus.unclearAudio,
        statusDescription: 'لم يتم التعرف على الصوت أو الآية بوضوح',
      );
    }

    // 2. Dynamic Programming Global Sequence Alignment (Needleman-Wunsch)
    final n = canonicalWords.length;
    final m = spokenWords.length;
    const int gapPenalty = -2;

    final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    for (int i = 0; i <= n; i++) {
      dp[i][0] = i * gapPenalty;
    }
    for (int j = 0; j <= m; j++) {
      dp[0][j] = j * gapPenalty;
    }

    int scorePair(int i, int j) {
      if (_wordsMatch(canonicalWords[i], spokenWords[j])) return 4;
      final sim = _similarity(canonicalWords[i], spokenWords[j]);
      if (sim >= 0.6) return 2; // Close substitution (e.g. letter swap or slight variation)
      return -2;
    }

    for (int i = 1; i <= n; i++) {
      for (int j = 1; j <= m; j++) {
        final match = dp[i - 1][j - 1] + scorePair(i - 1, j - 1);
        final del = dp[i - 1][j] + gapPenalty; // missing canonical word
        final ins = dp[i][j - 1] + gapPenalty; // extra spoken word
        dp[i][j] = max(match, max(del, ins));
      }
    }

    // Backtrack alignment
    final List<EvaluatedWord> aligned = [];
    int i = n;
    int j = m;
    int extraCount = 0;

    while (i > 0 || j > 0) {
      if (i > 0 && j > 0) {
        final pairScore = scorePair(i - 1, j - 1);
        if (dp[i][j] == dp[i - 1][j - 1] + pairScore) {
          final rawWord = canonicalWords[i - 1];
          final spoken = spokenWords[j - 1];
          final clean = normalizeArabic(rawWord);
          final spot = ruleByWord[clean];
          final exact = _wordsMatch(rawWord, spoken);
          final sim = _similarity(rawWord, spoken);

          if (exact) {
            final tashkeelMismatch = strictness != EvaluationStrictness.beginner &&
                _hasExplicitTashkeelMismatch(rawWord, spoken);
            if (tashkeelMismatch) {
              aligned.add(
                EvaluatedWord(
                  index: i - 1,
                  textUthmani: rawWord,
                  textClean: clean,
                  status: strictness == EvaluationStrictness.advanced
                      ? WordStatus.substituted
                      : WordStatus.needsAttention,
                  spokenText: spoken,
                  correction: rawWord,
                  ruleTitle: 'اختلاف في حركة التشكيل',
                  ruleCategory: 'التشكيل والنطق',
                  advice: 'اضبط حركات التشكيل بدقة كما في الرسم العثماني: ﴿ $rawWord ﴾.',
                ),
              );
            } else {
              aligned.add(
                EvaluatedWord(
                  index: i - 1,
                  textUthmani: rawWord,
                  textClean: clean,
                  status: WordStatus.correct,
                  ruleTitle: strictness == EvaluationStrictness.beginner ? null : spot?.rule.title,
                  ruleCategory: strictness == EvaluationStrictness.beginner ? null : spot?.rule.category,
                  advice: strictness == EvaluationStrictness.beginner ? null : spot?.rule.explanation,
                ),
              );
            }
          } else {
            final makhrajHint = strictness == EvaluationStrictness.beginner
                ? null
                : _detectMakhrajConfusion(rawWord, spoken);
            aligned.add(
              EvaluatedWord(
                index: i - 1,
                textUthmani: rawWord,
                textClean: clean,
                status: WordStatus.substituted,
                spokenText: spoken,
                correction: rawWord,
                ruleTitle: sim >= 0.6 ? 'اختلاف في نطق الكلمة أو الحرف' : 'كلمة مختلفة عن الآية',
                ruleCategory: makhrajHint != null ? 'مخارج الحروف' : 'صحة اللفظ والحفظ',
                advice: makhrajHint ??
                    (strictness == EvaluationStrictness.beginner
                        ? 'الكلمة الصحيحة في الآية هي ﴿ $rawWord ﴾.'
                        : 'النطق الصحيح للآية هو ﴿ $rawWord ﴾ بالرسم والتشكيل الكامل.'),
              ),
            );
          }
          i--;
          j--;
          continue;
        }
      }

      if (i > 0 && dp[i][j] == dp[i - 1][j] + gapPenalty) {
        final rawWord = canonicalWords[i - 1];
        final clean = normalizeArabic(rawWord);
        final spot = ruleByWord[clean];
        aligned.add(
          EvaluatedWord(
            index: i - 1,
            textUthmani: rawWord,
            textClean: clean,
            status: WordStatus.missing,
            correction: rawWord,
            ruleTitle: 'كلمة ناقصة لم تُسمع',
            ruleCategory: 'صحة الحفظ',
            advice: spot != null
                ? 'تنطق ﴿ $rawWord ﴾ مع مراعاة ${spot.rule.title}.'
                : 'احرص على قراءة ﴿ $rawWord ﴾ في موضعها دون إسقاط.',
          ),
        );
        i--;
      } else if (j > 0) {
        extraCount++;
        final spoken = spokenWords[j - 1];
        aligned.add(
          EvaluatedWord(
            index: n + extraCount,
            textUthmani: spoken,
            textClean: normalizeArabic(spoken),
            status: WordStatus.extra,
            spokenText: spoken,
            ruleTitle: 'كلمة زائدة ليست من الآية',
            ruleCategory: 'صحة الحفظ',
            advice: 'تأكد من عدم زيادة ألفاظ خارج نص الآية الكريمة.',
          ),
        );
        j--;
      }
    }

    final orderedWords = aligned.reversed.toList();
    final canonicalEvaluated = orderedWords.where((w) => w.status != WordStatus.extra).toList();
    final correctCount = canonicalEvaluated.where((w) => w.status == WordStatus.correct).length;
    final substitutedCount = canonicalEvaluated.where((w) => w.status == WordStatus.substituted).length;
    final attentionCount = canonicalEvaluated.where((w) => w.status == WordStatus.needsAttention).length;
    final missingCount = canonicalEvaluated.where((w) => w.status == WordStatus.missing).length;

    // 3. Level-aware Scoring Breakdown
    final double subMemWeight = switch (strictness) {
      EvaluationStrictness.beginner => 0.5,
      EvaluationStrictness.intermediate => 0.4,
      EvaluationStrictness.advanced => 0.35,
    };
    final memRatio = n > 0
        ? ((correctCount + attentionCount * 0.75 + substitutedCount * subMemWeight) / n)
        : 0.0;
    final int memScore = ((memRatio * 100) - (extraCount * (strictness == EvaluationStrictness.advanced ? 6 : 4)))
        .round()
        .clamp(0, 100);

    final int pronScore = n > 0
        ? (((((correctCount + attentionCount * (strictness == EvaluationStrictness.beginner ? 1.0 : 0.45)) / n) * 100) -
                (extraCount * (strictness == EvaluationStrictness.advanced ? 4 : 3))))
            .round()
            .clamp(0, 100)
        : 0;

    // Tajweed checks tailored to the selected level
    final List<String> tajweedNotes = [];
    if (strictness == EvaluationStrictness.advanced && extractedSpots.isNotEmpty) {
      for (final spot in extractedSpots.take(6)) {
        tajweedNotes.add(
          '${spot.rule.title} في ﴿ ${spot.word} ﴾: ${spot.rule.explanation}',
        );
      }
    } else if (strictness == EvaluationStrictness.intermediate && extractedSpots.isNotEmpty) {
      for (final spot in extractedSpots.take(2)) {
        tajweedNotes.add('${spot.rule.title} في ﴿ ${spot.word} ﴾');
      }
      if (extractedSpots.length > 2) {
        tajweedNotes.add('يوجد ${extractedSpots.length} مواضع تجويدية في الآية؛ اختر مستوى «متقن» للتفصيل الكامل.');
      }
    } else if (strictness == EvaluationStrictness.beginner) {
      tajweedNotes.add(
        'تم التقييم بمستوى المبتدئ (كلمات فقط)؛ انتقل إلى «متوسط» أو «متقن» عند إتقان حفظ الكلمات.',
      );
    }

    // Distinguish completely wrong verse / noise vs partial mistakes vs full match
    final RecitationStatus finalStatus;
    final String statusDesc;
    final int tajweedScore;

    if (correctCount == 0 && substitutedCount == 0 && attentionCount == 0) {
      finalStatus = RecitationStatus.unclearAudio;
      statusDesc = 'الكلام المسموع لا يطابق كلمات الآية المطلوبة';
      tajweedScore = 0;
      tajweedNotes.insert(0, 'تم سماع: "$spokenTranscript" وهو لا يطابق الآية المطلوبة.');
    } else if (missingCount > 0 || substitutedCount > 0 || attentionCount > 0 || extraCount > 0) {
      finalStatus = RecitationStatus.hasMistakes;
      final issueCount = missingCount + substitutedCount + attentionCount + extraCount;
      statusDesc = 'تمت المطابقة: $correctCount من $n كلمة صحيحة (يوجد $issueCount ملاحظات)';
      tajweedScore = strictness == EvaluationStrictness.beginner
          ? memScore
          : (strictness == EvaluationStrictness.advanced
              ? (pronScore - (substitutedCount * 6 + missingCount * 5 + extraCount * 5)).clamp(0, 100)
              : pronScore);
    } else {
      finalStatus = RecitationStatus.matched;
      statusDesc = 'تلاوة مطابقة لجميع كلمات الآية بفضل الله ($correctCount / $n)';
      tajweedScore = strictness == EvaluationStrictness.beginner ? 100 : 95;
      if (extractedSpots.isNotEmpty && strictness != EvaluationStrictness.beginner) {
        tajweedNotes.add(
          strictness == EvaluationStrictness.advanced
              ? 'جميع الكلمات صحيحة؛ قارن نطقك بتلاوة الشيخ للتأكد من إتمام أزمنة المدود والغنن والقلقلة.'
              : 'جميع كلمات الآية سليمة؛ قارن صوتك بالقارئ لإحكام التشكيل ومخارج الحروف.',
        );
      }
    }

    final int overallScore = switch (strictness) {
      EvaluationStrictness.beginner =>
        ((memScore * 0.80) + (pronScore * 0.20)).round().clamp(0, 100),
      EvaluationStrictness.intermediate =>
        ((memScore * 0.45) + (pronScore * 0.35) + (tajweedScore * 0.20)).round().clamp(0, 100),
      EvaluationStrictness.advanced =>
        ((memScore * 0.35) + (pronScore * 0.35) + (tajweedScore * 0.30)).round().clamp(0, 100),
    };

    final String summaryFeedback;
    if (finalStatus == RecitationStatus.matched) {
      summaryFeedback = switch (strictness) {
        EvaluationStrictness.beginner =>
          'أحسنت! تم حفظ ونطق جميع كلمات الآية (${canonicalWords.length} كلمة) بنجاح على مستوى المبتدئ.',
        EvaluationStrictness.intermediate =>
          'ممتاز! تمت مطابقة كلمات الآية (${canonicalWords.length} كلمة) وتشكيلها ونطقها بمستوى المتوسط.',
        EvaluationStrictness.advanced =>
          'ما شاء الله! تمت مطابقة الآية (${canonicalWords.length} كلمة) بمستوى المتقن؛ استمع للقارئ لمراجعة أزمنة المدود والغنن.',
      };
    } else if (finalStatus == RecitationStatus.unclearAudio) {
      summaryFeedback =
          'الكلام المسجّل ("$spokenTranscript") لم يطابق كلمات الآية المحددة. تأكد من تلاوة الآية المطلوبة بوضوح.';
    } else {
      summaryFeedback =
          'تم رصد $correctCount كلمة صحيحة من أصل $n؛ راجع الكلمات المميّزة وأعد التسميع.';
    }

    return RecitationEvaluationResult(
      surahNumber: surahNumber,
      ayahNumber: ayahNumber,
      ayahText: canonicalAyahText,
      words: orderedWords,
      totalScore: overallScore,
      memorizationScore: memScore,
      pronunciationScore: pronScore,
      tajweedScore: tajweedScore,
      correctWordsCount: correctCount,
      totalWordsCount: canonicalWords.length,
      tajweedNotes: tajweedNotes,
      summaryFeedback: summaryFeedback,
      isAccurate: finalStatus == RecitationStatus.matched,
      status: finalStatus,
      statusDescription: statusDesc,
      strictness: strictness,
    );
  }
}

/// Top-level isolate entrypoint for `compute()` so heavy sequence alignment
/// and Tajweed parsing never block or crash the main UI thread.
RecitationEvaluationResult computeRecitationEvaluation(Map<String, dynamic> args) {
  final strictnessIdx = (args['strictnessIndex'] as int?) ?? EvaluationStrictness.advanced.index;
  final strictness = strictnessIdx >= 0 && strictnessIdx < EvaluationStrictness.values.length
      ? EvaluationStrictness.values[strictnessIdx]
      : EvaluationStrictness.advanced;

  return RecitationEvaluator.evaluate(
    surahNumber: args['surahNumber'] as int? ?? 1,
    ayahNumber: args['ayahNumber'] as int? ?? 1,
    canonicalAyahText: args['canonicalAyahText'] as String? ?? '',
    spokenTranscript: args['spokenTranscript'] as String? ?? '',
    tajweedMarkup: args['tajweedMarkup'] as String?,
    strictness: strictness,
  );
}
