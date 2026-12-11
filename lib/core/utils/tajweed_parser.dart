import 'package:flutter/material.dart';

class TajweedRuleMeta {
  final String code;
  final String title;
  final String category;
  final Color lightColor;
  final Color darkColor;
  final String explanation;
  final String sampleWord;

  const TajweedRuleMeta({
    required this.code,
    required this.title,
    required this.category,
    required this.lightColor,
    required this.darkColor,
    required this.explanation,
    required this.sampleWord,
  });

  Color colorForTheme(bool isDark) => isDark ? darkColor : lightColor;
}

class TajweedSegment {
  final String text;
  final String? ruleCode;
  final TajweedRuleMeta? rule;

  const TajweedSegment({
    required this.text,
    this.ruleCode,
    this.rule,
  });

  bool get hasRule => rule != null;
}

class ExtractedTajweedSpot {
  final String word;
  final String ruleCode;
  final TajweedRuleMeta rule;
  final String matchedSegment;

  const ExtractedTajweedSpot({
    required this.word,
    required this.ruleCode,
    required this.rule,
    required this.matchedSegment,
  });
}

class TajweedParser {
  TajweedParser._();

  /// Complete scholarly catalog matching all 17 AlQuran-Tajweed encoding tags
  static const Map<String, TajweedRuleMeta> rulesCatalog = {
    // 1. أحكام المدود (درجات الأحمر والبرتقالي والعنبر)
    'm': TajweedRuleMeta(
      code: 'm',
      title: 'مد لازم (6 حركات)',
      category: 'المدود',
      lightColor: Color(0xFFB71C1C),
      darkColor: Color(0xFFFF6B6B),
      explanation: 'مد لازم كلمي أو حرفي يُمد بمقدار 6 حركات لزوماً وصلاً ووقفاً.',
      sampleWord: 'ٱلضَّآلِّينَ',
    ),
    'o': TajweedRuleMeta(
      code: 'o',
      title: 'مد متصل أو منفصل (4-5 حركات)',
      category: 'المدود',
      lightColor: Color(0xFFD84315),
      darkColor: Color(0xFFFF8A65),
      explanation: 'مد واجب متصل في كلمة واحدة أو جائز منفصل في كلمتين بسبب الهمز.',
      sampleWord: 'بِمَآ أُنزِلَ',
    ),
    'p': TajweedRuleMeta(
      code: 'p',
      title: 'مد عارض للسكون / لين (2-4-6 حركات)',
      category: 'المدود',
      lightColor: Color(0xFFE65100),
      darkColor: Color(0xFFFFB74D),
      explanation: 'مد عارض بسبب سكون الحرف الأخير للوقف، ويجوز فيه القصر والتوسط والطول.',
      sampleWord: 'ٱلرَّحِيمِ',
    ),
    'n': TajweedRuleMeta(
      code: 'n',
      title: 'مد طبيعي / خنجري (حركتان)',
      category: 'المدود',
      lightColor: Color(0xFFA16207),
      darkColor: Color(0xFFF6C453),
      explanation: 'مد طبيعي أصلي يُمد بمقدار حركتين فقط دون زيادة أو نقص.',
      sampleWord: 'ٱلرَّحْمَٰنِ',
    ),

    // 2. القلقلة (الأزرق السماوي)
    'q': TajweedRuleMeta(
      code: 'q',
      title: 'قلقلة (قطب جد)',
      category: 'القلقلة',
      lightColor: Color(0xFF0284C7),
      darkColor: Color(0xFF38BDF8),
      explanation: 'اضطراب المخرج عند النطق بأحد حروف (ق ط ب ج د) حال سكونها وصلاً أو وقفاً.',
      sampleWord: 'أَحَدٌ',
    ),

    // 3. الغنن والإخفاء والإقلاب والإدغام
    'g': TajweedRuleMeta(
      code: 'g',
      title: 'غنة مشددة (حركتان)',
      category: 'الغنن',
      lightColor: Color(0xFF15803D),
      darkColor: Color(0xFF4ADE80),
      explanation: 'غنة أكمل ما تكون في النون والميم المشددتين تخرج من الخيشوم حركتين.',
      sampleWord: 'إِنَّ',
    ),
    'f': TajweedRuleMeta(
      code: 'f',
      title: 'إخفاء حقيقي بغنة (حركتان)',
      category: 'النون والتنوين',
      lightColor: Color(0xFF0F766E),
      darkColor: Color(0xFF2DD4BF),
      explanation: 'النطق بالنون الساكنة أو التنوين بصفة بين الإظهار والإدغام مع غنة حركتين.',
      sampleWord: 'يُنفِقُونَ',
    ),
    'c': TajweedRuleMeta(
      code: 'c',
      title: 'إخفاء شفوي بغنة (حركتان)',
      category: 'الميم الساكنة',
      lightColor: Color(0xFF0D9488),
      darkColor: Color(0xFF5EEAD4),
      explanation: 'إخفاء الميم الساكنة عند الباء مع تلامس لطيف للشفتين وغنة حركتين.',
      sampleWord: 'هُم بِمُؤْمِنِينَ',
    ),
    'i': TajweedRuleMeta(
      code: 'i',
      title: 'إقلاب (ميم مخفاة بغنة)',
      category: 'النون والتنوين',
      lightColor: Color(0xFF1D4ED8),
      darkColor: Color(0xFF60A5FA),
      explanation: 'قلب النون الساكنة أو التنوين ميماً مخفاة بغنة حركتين عند ملاقاة الباء.',
      sampleWord: 'أَلِيمُۢ بِمَا',
    ),
    'a': TajweedRuleMeta(
      code: 'a',
      title: 'إدغام بغنة (حروف ينمو)',
      category: 'النون والتنوين',
      lightColor: Color(0xFF047857),
      darkColor: Color(0xFF34D399),
      explanation: 'إدغام النون الساكنة أو التنوين في الياء أو النون أو الميم أو الواو بغنة حركتين.',
      sampleWord: 'مَن يَقُولُ',
    ),
    'w': TajweedRuleMeta(
      code: 'w',
      title: 'إدغام مثلين شفوي بغنة',
      category: 'الميم الساكنة',
      lightColor: Color(0xFF059669),
      darkColor: Color(0xFF6EE7B7),
      explanation: 'إدغام الميم الساكنة في ميم متحركة بعدها لتصيرا ميماً مشددة بغنة حركتين.',
      sampleWord: 'قُلُوبِهِم مَّرَضٌ',
    ),
    'u': TajweedRuleMeta(
      code: 'u',
      title: 'إدغام بغير غنة (اللام والراء)',
      category: 'النون والتنوين',
      lightColor: Color(0xFF475569),
      darkColor: Color(0xFF94A3B8),
      explanation: 'إدغام النون الساكنة أو التنوين في اللام أو الراء إدغاماً كاملاً بلا غنة.',
      sampleWord: 'مِن رَّبِّهِمْ',
    ),
    'd': TajweedRuleMeta(
      code: 'd',
      title: 'إدغام متجانسين',
      category: 'الإدغام العام',
      lightColor: Color(0xFF4338CA),
      darkColor: Color(0xFF818CF8),
      explanation: 'إدغام حرفين اتفقا مخرجاً واختلفا صفة نحو (قد تَّبيّن) و(أردتُّم).',
      sampleWord: 'قَد تَّبَيَّنَ',
    ),
    'b': TajweedRuleMeta(
      code: 'b',
      title: 'إدغام متقاربين',
      category: 'الإدغام العام',
      lightColor: Color(0xFF6D28D9),
      darkColor: Color(0xFFA78BFA),
      explanation: 'إدغام حرفين تقاربا مخرجاً وصفة نحو اللام في الراء والقاف في الكاف.',
      sampleWord: 'وَقُل رَّبِّ',
    ),

    // 4. ما لا يُلفظ وصلاً (الرمادي الخافت)
    'h': TajweedRuleMeta(
      code: 'h',
      title: 'همزة وصل (تسقط وصلاً)',
      category: 'ما لا يُلفظ وصلاً',
      lightColor: Color(0xFF64748B),
      darkColor: Color(0xFF94A3B8),
      explanation: 'همزة وصل يُنطق بها عند البدء وتسقط في درج الكلام ووصله.',
      sampleWord: 'ٱللَّهِ',
    ),
    'l': TajweedRuleMeta(
      code: 'l',
      title: 'لام شمسية (مدغمة)',
      category: 'ما لا يُلفظ وصلاً',
      lightColor: Color(0xFF64748B),
      darkColor: Color(0xFF94A3B8),
      explanation: 'لام شمسية تكتب ولا تنطق بل تدغم في الحرف المشدد الذي يليها.',
      sampleWord: 'ٱلرَّحْمَٰنِ',
    ),
    's': TajweedRuleMeta(
      code: 's',
      title: 'حرف صامت لا يُلفظ',
      category: 'ما لا يُلفظ وصلاً',
      lightColor: Color(0xFF64748B),
      darkColor: Color(0xFF94A3B8),
      explanation: 'حرف مرسوم في المصحف لا يُلفظ مثل الألف الفارقة أو واو العلة المكتوبة.',
      sampleWord: 'قَاتِلُواْ',
    ),
  };

  /// Strip all tajweed markup brackets cleanly (handling nested tags cleanly via stack)
  static String stripMarkup(String input) {
    if (!input.contains('[')) return input;
    return parse(input).map((e) => e.text).join();
  }

  /// Replace U+06DF (broken decorative circle in KFGQPC HAFS v0.18) with U+06E0,
  /// and normalize Imalah (U+06EA -> U+065C) and Ishmam (U+06EB -> U+06EC) for
  /// DigitalKhatt Madinah Mushaf OpenType shaping without dotted circles.
  static String sanitizeUthmaniGlyphs(String input) {
    var out = input;
    if (out.contains('\u06DF')) out = out.replaceAll('\u06DF', '\u06E0');
    if (out.contains('\u06EA')) out = out.replaceAll('\u06EA', '\u065C');
    if (out.contains('\u06EB')) out = out.replaceAll('\u06EB', '\u06EC');
    return out;
  }

  static bool _isArabicCombiningMark(int cp) {
    return (cp >= 0x0610 && cp <= 0x061A) ||
        (cp >= 0x064B && cp <= 0x065F) ||
        cp == 0x0670 ||
        (cp >= 0x06D6 && cp <= 0x06DC) ||
        (cp >= 0x06DF && cp <= 0x06E4) ||
        (cp == 0x06E7 || cp == 0x06E8) ||
        (cp >= 0x06EA && cp <= 0x06ED);
  }

  /// Ensures no TajweedSegment starts with a combining mark detached from its base letter
  /// in the previous segment, preventing broken shaping / dotted circles (◌) across TextSpans.
  static List<TajweedSegment> _reattachLeadingCombiningMarks(
    List<TajweedSegment> input,
  ) {
    if (input.length < 2) return input;
    final result = <TajweedSegment>[input.first];
    for (int i = 1; i < input.length; i++) {
      final seg = input[i];
      if (seg.text.isEmpty) continue;

      int splitIdx = 0;
      while (splitIdx < seg.text.length &&
          _isArabicCombiningMark(seg.text.codeUnitAt(splitIdx))) {
        splitIdx++;
      }

      if (splitIdx > 0 && result.isNotEmpty) {
        final prev = result.last;
        final prevTrimmed = prev.text;
        if (prevTrimmed.isNotEmpty &&
            prevTrimmed.codeUnitAt(prevTrimmed.length - 1) != 0x20) {
          final leadingMarks = seg.text.substring(0, splitIdx);
          result[result.length - 1] = TajweedSegment(
            text: prev.text + leadingMarks,
            ruleCode: prev.ruleCode,
            rule: prev.rule,
          );
          final rest = seg.text.substring(splitIdx);
          if (rest.isNotEmpty) {
            result.add(TajweedSegment(
              text: rest,
              ruleCode: seg.ruleCode,
              rule: seg.rule,
            ));
          }
          continue;
        }
      }
      result.add(seg);
    }
    return result;
  }

  /// Stack-based parser supporting all 17 codes AND nested tags like [o[ُوٓ[s[اْ]‌ۚ]
  static List<TajweedSegment> parse(String raw) {
    if (raw.isEmpty) return const [];
    raw = sanitizeUthmaniGlyphs(raw);

    final segments = <TajweedSegment>[];
    final List<String> codeStack = [];
    final buffer = StringBuffer();

    void flushBuffer() {
      if (buffer.isEmpty) return;
      final activeCode = codeStack.isNotEmpty ? codeStack.last : null;
      segments.add(
        TajweedSegment(
          text: buffer.toString(),
          ruleCode: activeCode,
          rule: activeCode != null ? rulesCatalog[activeCode] : null,
        ),
      );
      buffer.clear();
    }

    int i = 0;
    final len = raw.length;
    while (i < len) {
      final ch = raw[i];
      if (ch == '[') {
        // Match pattern: [<letters>(:<digits>)?[
        final closeTagIdx = _matchOpenTagEnd(raw, i);
        if (closeTagIdx != -1) {
          flushBuffer();
          final tagHeader = raw.substring(i + 1, closeTagIdx);
          final colonIdx = tagHeader.indexOf(':');
          final code = (colonIdx != -1 ? tagHeader.substring(0, colonIdx) : tagHeader).toLowerCase();
          codeStack.add(code);
          i = closeTagIdx + 1;
          continue;
        }
      } else if (ch == ']' && codeStack.isNotEmpty) {
        flushBuffer();
        codeStack.removeLast();
        i++;
        continue;
      }

      buffer.write(ch);
      i++;
    }

    flushBuffer();
    return _reattachLeadingCombiningMarks(segments);
  }

  static int _matchOpenTagEnd(String s, int start) {
    // Expect `[` at `start`, followed by 1..3 ascii letters, optional `:` + digits, and another `[`
    int j = start + 1;
    if (j >= s.length) return -1;

    int letterCount = 0;
    while (j < s.length && _isAsciiLetter(s.codeUnitAt(j))) {
      letterCount++;
      j++;
      if (letterCount > 4) return -1;
    }
    if (letterCount == 0 || j >= s.length) return -1;

    if (s[j] == ':') {
      j++;
      int digitCount = 0;
      while (j < s.length && _isDigit(s.codeUnitAt(j))) {
        digitCount++;
        j++;
      }
      if (digitCount == 0 || j >= s.length) return -1;
    }

    if (j < s.length && s[j] == '[') {
      return j;
    }
    return -1;
  }

  static bool _isAsciiLetter(int c) => (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
  static bool _isDigit(int c) => c >= 48 && c <= 57;

  /// Build Flutter TextSpans for an Ayah's Tajweed markup (or plain text if disabled)
  static List<InlineSpan> buildTextSpans({
    required String? tajweedText,
    required String fallbackPlainText,
    required bool enableColors,
    required bool isDark,
    required TextStyle baseStyle,
  }) {
    if (!enableColors || tajweedText == null || tajweedText.isEmpty) {
      return [TextSpan(text: sanitizeUthmaniGlyphs(fallbackPlainText), style: baseStyle)];
    }

    final segments = parse(tajweedText);
    return segments.map((seg) {
      if (seg.rule == null) {
        return TextSpan(text: seg.text, style: baseStyle);
      }
      return TextSpan(
        text: seg.text,
        style: baseStyle.copyWith(
          color: seg.rule!.colorForTheme(isDark),
        ),
      );
    }).toList();
  }

  /// Extract distinct salient Tajweed rules from an Ayah for UI display & AI prompting.
  /// Excludes minor structural tags (`h`, `l`, `s`, `n`) unless requested so educational focus stays crisp.
  static List<ExtractedTajweedSpot> extractWordRules(
    String tajweedText, {
    bool includeSilentAndNormalMadd = false,
  }) {
    if (tajweedText.isEmpty) return const [];
    final spots = <ExtractedTajweedSpot>[];
    final seenKey = <String>{};
    const minorCodes = {'h', 'l', 's', 'n'};

    // Split on spaces outside or inside tokens - parsing whole text then scanning segments works nicely,
    // or splitting raw string by spaces only where tag brackets are balanced!
    final wordsRaw = _splitMarkupByWords(tajweedText);
    for (final rawWord in wordsRaw) {
      final cleanWord = stripMarkup(rawWord).trim();
      if (cleanWord.isEmpty) continue;
      final segments = parse(rawWord);
      for (final seg in segments) {
        final code = seg.ruleCode;
        final rule = seg.rule;
        if (code == null || rule == null) continue;
        if (!includeSilentAndNormalMadd && minorCodes.contains(code)) continue;
        final key = '$cleanWord::$code';
        if (seenKey.add(key)) {
          spots.add(
            ExtractedTajweedSpot(
              word: cleanWord,
              ruleCode: code,
              rule: rule,
              matchedSegment: seg.text,
            ),
          );
        }
      }
    }
    return spots;
  }

  /// Split tajweed-encoded string into chunks separated by whitespace
  /// (handling tags that wrap spaces between two words like `[a:21[دًى م]ّ`).
  static List<String> _splitMarkupByWords(String raw) {
    final result = <String>[];
    final current = StringBuffer();
    final List<String> activeCodes = [];

    int i = 0;
    while (i < raw.length) {
      final ch = raw[i];
      if (ch == '[') {
        final closeTagIdx = _matchOpenTagEnd(raw, i);
        if (closeTagIdx != -1) {
          final tag = raw.substring(i, closeTagIdx + 1);
          final header = raw.substring(i + 1, closeTagIdx);
          final colonIdx = header.indexOf(':');
          final code = (colonIdx != -1 ? header.substring(0, colonIdx) : header).toLowerCase();
          activeCodes.add(code);
          current.write(tag);
          i = closeTagIdx + 1;
          continue;
        }
      } else if (ch == ']' && activeCodes.isNotEmpty) {
        activeCodes.removeLast();
        current.write(ch);
        i++;
        continue;
      } else if (ch.trim().isEmpty) {
        // Space reached: if inside an active cross-word tag (e.g. Idgham between two words), keep it together
        // so both words appear in the same ExtractedTajweedSpot!
        if (activeCodes.isEmpty) {
          if (current.isNotEmpty) {
            result.add(current.toString());
            current.clear();
          }
          i++;
          continue;
        }
      }
      current.write(ch);
      i++;
    }
    if (current.isNotEmpty) {
      result.add(current.toString());
    }
    return result;
  }

  /// Legend categories grouped identically to Mushaf Tajweed standards
  static List<MapEntry<String, List<TajweedRuleMeta>>> get legendCategories {
    return [
      MapEntry('أحكام المدود (الأحمر والبرتقالي والعنبر)', [
        rulesCatalog['m']!,
        rulesCatalog['o']!,
        rulesCatalog['p']!,
        rulesCatalog['n']!,
      ]),
      MapEntry('القلقلة (الأزرق السماوي)', [
        rulesCatalog['q']!,
      ]),
      MapEntry('الغنن والإخفاء والإقلاب والإدغام', [
        rulesCatalog['g']!,
        rulesCatalog['f']!,
        rulesCatalog['c']!,
        rulesCatalog['i']!,
        rulesCatalog['a']!,
        rulesCatalog['w']!,
        rulesCatalog['u']!,
        rulesCatalog['d']!,
        rulesCatalog['b']!,
      ]),
      MapEntry('ما لا يُلفظ وصلاً (الرمادي)', [
        rulesCatalog['h']!,
        rulesCatalog['l']!,
        rulesCatalog['s']!,
      ]),
    ];
  }
}
