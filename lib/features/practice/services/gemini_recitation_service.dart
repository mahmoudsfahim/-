import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/utils/tajweed_parser.dart';
import '../domain/models/evaluation_models.dart';

class GeminiRecitationException implements Exception {
  final String message;
  final bool isApiKeyMissing;
  final bool isAudioTooShort;

  const GeminiRecitationException(
    this.message, {
    this.isApiKeyMissing = false,
    this.isAudioTooShort = false,
  });

  @override
  String toString() => message;
}

class GeminiRecitationService {
  final Dio _dio;

  // Securely configured via --dart-define or SharedPreferences
  static const String _envApiKey = String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');
  static const String _envModel = String.fromEnvironment('GEMINI_MODEL', defaultValue: 'gemini-3.8-flash');

  static const List<String> availableModels = [
    'gemini-3.8-flash',
    'gemini-3.6-flash',
    'gemini-3.5-flash',
    'gemini-flash-latest',
    'gemini-2.5-flash',
  ];

  static String? _cachedDynamicKey;
  static String? _cachedDynamicModel;

  GeminiRecitationService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 25),
                receiveTimeout: const Duration(seconds: 60),
                sendTimeout: const Duration(seconds: 30),
                headers: {'Content-Type': 'application/json'},
              ),
            );

  static Future<String> getEffectiveApiKey() async {
    if (_cachedDynamicKey != null && _cachedDynamicKey!.trim().isNotEmpty) {
      return _cachedDynamicKey!.trim();
    }
    if (_envApiKey.trim().isNotEmpty) {
      return _envApiKey.trim();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('gemini_api_key');
      if (saved != null && saved.trim().isNotEmpty) {
        _cachedDynamicKey = saved.trim();
        return saved.trim();
      }
    } catch (e) {
      if (kDebugMode) print('Error reading saved gemini_api_key: $e');
    }
    return '';
  }

  static Future<void> saveApiKey(String key) async {
    final trimmed = key.trim();
    _cachedDynamicKey = trimmed;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (trimmed.isEmpty) {
        await prefs.remove('gemini_api_key');
      } else {
        await prefs.setString('gemini_api_key', trimmed);
      }
    } catch (e) {
      if (kDebugMode) print('Error saving gemini_api_key: $e');
    }
  }

  static Future<void> clearApiKey() async {
    await saveApiKey('');
  }

  static Future<String> getSelectedModel() async {
    if (_cachedDynamicModel != null && _cachedDynamicModel!.trim().isNotEmpty) {
      return _cachedDynamicModel!.trim();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('gemini_model');
      if (saved != null && saved.trim().isNotEmpty) {
        _cachedDynamicModel = saved.trim();
        return saved.trim();
      }
    } catch (_) {}
    return _envModel;
  }

  static Future<void> saveSelectedModel(String model) async {
    final trimmed = model.trim();
    _cachedDynamicModel = trimmed;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('gemini_model', trimmed);
    } catch (_) {}
  }

  static Future<bool> isKeyAvailable() async {
    final key = await getEffectiveApiKey();
    return key.isNotEmpty;
  }

  static bool get isApiKeyConfigured =>
      _envApiKey.trim().isNotEmpty || (_cachedDynamicKey != null && _cachedDynamicKey!.trim().isNotEmpty);

  static String get configuredModel => _cachedDynamicModel ?? _envModel;

  /// Validate a Gemini API key against /v1beta/models and detect the best available Flash model.
  Future<({bool valid, String message, String? detectedModel})> validateApiKey(String rawKey) async {
    final apiKey = rawKey.trim();
    if (apiKey.isEmpty) {
      return (valid: false, message: 'الرجاء إدخال المفتاح أولاً.', detectedModel: null);
    }
    try {
      final response = await _dio.get(
        'https://generativelanguage.googleapis.com/v1beta/models',
        options: Options(headers: {'x-goog-api-key': apiKey}),
      );
      if (response.statusCode == 200 && response.data is Map) {
        final modelsRaw = (response.data['models'] as List<dynamic>?) ?? [];
        final modelNames = modelsRaw
            .map((m) => (m['name'] as String? ?? '').replaceFirst('models/', ''))
            .where((n) => n.isNotEmpty)
            .toList();

        String? bestModel;
        for (final preferred in availableModels) {
          if (modelNames.contains(preferred)) {
            bestModel = preferred;
            break;
          }
        }
        bestModel ??= modelNames.where((n) => n.contains('flash') && !n.contains('tts')).firstOrNull;
        return (
          valid: true,
          message: bestModel != null
              ? 'تم التحقق من المفتاح بنجاح (النموذج النشط: $bestModel)'
              : 'تم التحقق من المفتاح بنجاح!',
          detectedModel: bestModel,
        );
      }
      return (valid: false, message: 'تعذر التحقق من المفتاح (رمز ${response.statusCode}).', detectedModel: null);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final apiMsg = _extractApiErrorMessage(e.response?.data);
      if (status == 400 || status == 401 || status == 403) {
        return (valid: false, message: 'المفتاح غير صالح أو محظور: ${apiMsg ?? "تأكد من نسخه كاملاً"}', detectedModel: null);
      }
      return (valid: false, message: 'تعذر الاتصال بخادم Gemini: ${e.message ?? "تحقق من الإنترنت"}', detectedModel: null);
    } catch (e) {
      return (valid: false, message: 'خطأ غير متوقع: $e', detectedModel: null);
    }
  }

  static String? _extractApiErrorMessage(dynamic data) {
    try {
      if (data is Map && data['error'] is Map) {
        return data['error']['message']?.toString();
      }
    } catch (_) {}
    return null;
  }

  static String _mimeTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.mp3')) return 'audio/mp3';
    if (lower.endsWith('.aac')) return 'audio/aac';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.flac')) return 'audio/flac';
    return 'audio/mp4';
  }

  static String _stripJsonFences(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      trimmed = trimmed
          .replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '')
          .replaceFirst(RegExp(r'\s*```\s*$'), '')
          .trim();
    }
    return trimmed;
  }

  /// Evaluate recorded audio file against canonical Quran Ayah + expected Tajweed rules
  Future<RecitationEvaluationResult> evaluateRecitation({
    required File audioFile,
    required int surahNumber,
    required int ayahNumber,
    required String surahName,
    required String canonicalAyahText,
    required int audioDurationSeconds,
    int? audioDurationMs,
    String? tajweedMarkup,
    EvaluationStrictness strictness = EvaluationStrictness.advanced,
  }) async {
    // 1. Guard against recordings that are too short or silent
    final effectiveMs = audioDurationMs ?? (audioDurationSeconds * 1000);
    if (effectiveMs < 800 && audioDurationSeconds < 1) {
      throw const GeminiRecitationException(
        'التسجيل الصوتي قصير جداً (أقل من ثانية واحدة). يرجى التلاوة بوضوح وإعادة المحاولة.',
        isAudioTooShort: true,
      );
    }

    if (!await audioFile.exists()) {
      throw const GeminiRecitationException('لم يتم العثور على ملف التسجيل الصوتي.');
    }

    final fileLength = await audioFile.length();
    if (fileLength < 2000) {
      throw const GeminiRecitationException(
        'التسجيل الصوتي غير مكتمل أو صامت. يرجى التلاوة بصوت واضح بالقرب من الميكروفون وإعادة المحاولة.',
        isAudioTooShort: true,
      );
    }

    // 2. Check API key configuration
    final apiKey = await getEffectiveApiKey();
    if (apiKey.isEmpty) {
      throw const GeminiRecitationException(
        'مفتاح Gemini API غير مضبوط. يرجى إدخال مفتاح API الخاص بك لتفعيل التحليل الصوتي المباشر للتلاوة والتجويد.',
        isApiKeyMissing: true,
      );
    }

    // 3. Read and encode audio to Base64
    final audioBytes = await audioFile.readAsBytes();
    final base64Audio = base64Encode(audioBytes);
    final mimeType = _mimeTypeForPath(audioFile.path);

    final canonicalWords = canonicalAyahText
        .split(RegExp(r'\s+'))
        .where((w) => w.trim().isNotEmpty)
        .toList();

    // 4. Extract true Tajweed spots from quran.db markup (if available) to guide strict Tajweed auditing
    final extractedSpots = (tajweedMarkup != null && tajweedMarkup.isNotEmpty)
        ? TajweedParser.extractWordRules(tajweedMarkup)
        : const <ExtractedTajweedSpot>[];

    final tajweedExpectationSection = extractedSpots.isNotEmpty
        ? '\nأحكام التجويد المرجعية المطلوب التحقق من أدائها في هذه الآية:\n'
            '${extractedSpots.map((s) => '- في موضع "${s.word}" (الجزء "${s.matchedSegment}"): ${s.rule.title} — ${s.rule.explanation}').join('\n')}\n'
        : '';

    final modeInstruction = switch (strictness) {
      EvaluationStrictness.beginner =>
        'المستوى المختار: (مبتدئ - كلمات فقط). ركّز على حفظ الكلمات وتسلسلها وصحة الألفاظ الأساسية دون التشديد على دقائق التشكيل أو أزمنة المدود والغُنن. لا تخفّض الدرجة بسبب أحكام التجويد الدقيقة ما دامت الكلمات صحيحة، واكتفِ بتوجيهات عامة لطيفة.',
      EvaluationStrictness.intermediate =>
        'المستوى المختار: (متوسط - تشكيل ونطق). تحقّق بدقة من سلامة الكلمات وحركات التشكيل (الفتحة والضمة والكسرة والسكون والشدة والتنوين) ومخارج الحروف الأساسية (مثل الذال/الزاي، الثاء/السين، الضاد/الظاء)، ونبّه للأحكام التجويدية الظاهرة كالمد اللازم والقلقلة الواضحة.',
      EvaluationStrictness.advanced =>
        'المستوى المختار: (متقن - تجويد ومخارج وأزمنة). فحص صارم ودقيق للغاية على مستوى الإجازة: الكلمات والتشكيل، مخارج الحروف وصفاتها، التفخيم والترقيق، ومقادير أزمنة المدود (الطبيعي حركتان، المتصل والمنفصل 4-5، اللازم 6) والغُنن ومراتب القلقلة، وسجّل أي تقصير تجويدي كـ "tajweedWarning".',
    };

    // 5. Construct Structured Prompt with Quranic & Tajweed Evaluation Rules
    final systemPrompt = '''
أنت شيخ ومقرئ متقن ومُحكِّم في علم القراءات والتجويد برواية حفص عن عاصم من طريق الشاطبية.
مهمتك: الاستماع الحقيقي للتسجيل الصوتي المرفق للمتعلم ومطابقته حرفياً وصوتياً مع الآية المرجعية كلمة بكلمة، وحركة بحركة، وحكماً تجويدياً بحكم.
تنبيه حرج للأمانة العلمية:
- لا تجامل أبداً ولا تضع نتيجة مطابقة إذا كان هناك أي خطأ في النطق أو التشكيل أو إسقاط كلمة أو خلل تجويدي واضح أو كان الصوت فارغاً أو متلوّثاً بضوضاء أو يقرأ آية أخرى.
- إذا قرأ المتعلم كلاماً غير الآية المطلوبة أو لم يُسمع صوت تلاوة واضح، اجعل "recitationStatus": "unclearAudio" والدرجات منخفضة بصدق.

بيانات الآية المرجعية:
- سورة: $surahName (رقم $surahNumber)
- رقم الآية: $ayahNumber
- $modeInstruction
- نص الآية بالرسم العثماني والتشكيل الكامل:
"$canonicalAyahText"

قائمة كلمات الآية بالترتيب:
${canonicalWords.asMap().entries.map((e) => '${e.key}: ${e.value}').join('\n')}
$tajweedExpectationSection
قواعد الفحص الأربع الشاملة:
1. صحة الحفظ وترتيب الكلمات ("memorizationScore"): هل قرأ كل الكلمات دون نسيان ("missing") أو إبدال ("mistake") أو زيادة ("extra")؟
2. التشكيل وحركات الإعراب ("pronunciationScore"): هل نطق الفتحة والضمة والكسرة والسكون والشدة والتنوين بدقة؟ إذا خلط حركة (كفتح المضموم أو كسر المفتوح أو تحريك الساكن) سجّل الكلمة "mistake".
3. مخارج الحروف والتفخيم والترقيق: انتبه لمخارج الحروف اللثوية (ث، ذ، ظ) والحلقية والضاد، وضبط التفخيم والترقيق (خص ضغط قظ، والراء المرققة والمفخمة، ولام لفظ الجلالة).
4. أحكام التجويد العشرة التفصيلية ("tajweedScore"): افحص بدقة:
   - أحكام النون الساكنة والتنوين: الإظهار الحلقي، الإدغام (بغنة وبغير غنة)، الإقلاب، الإخفاء الحقيقي.
   - أحكام الميم الساكنة: الإخفاء الشفوي، الإدغام الشفوي، الإظهار الشفوي.
   - الغنة (في النون والميم المشددتين ومواضع الإدغام والإخفاء بمقدار حركتين).
   - أحكام المدود: المد الطبيعي (حركتان)، المتصل والمنفصل (4-5 حركات)، اللازم (6 حركات)، العارض للسكون.
   - القلقلة (قطب جد) ومراتبها (صغرى ووسطى وكبرى).
   عند أي تقصير تجويدي واضح صنّف الكلمة "tajweedWarning" واذكر اسم الحكم التجويدي الدقيق في "ruleTitle" (مثل: "ترك الإخفاء الحقيقي"، "عدم غنة الإدغام"، "ترك الإقلاب"، "إسقاط الإظهار الشفوي"، "قصر المد المتصل"، "ترك القلقلة الوسطى"، "ترقيق حرف مفخم") واذكر الحل العملي في "advice".

صنّف حالة كل كلمة إلى:
- "correct": الكلمة نُطقت كاملة بحركاتها وتجويدها على وجه صحيح.
- "mistake": أخطأ في التشكيل أو أبدل حرفاً أو كلمة.
- "missing": لم ينطق الكلمة أو سقطت من تلاوته.
- "tajweedWarning": الكلمة وتشكيلها صحيحان ولكن بها خطأ أو نقص تجويدي واضح (مثل قصر مد واجب أو ترك قلقلة أو إسقاط غنة).
- "extra": كلمة زائدة ليست من الآية.

حدّد "recitationStatus":
- "matched": إذا نُطقت الآية كاملة سليمة من الأخطاء اللفظية والتشكيل والأخطاء التجويدية المؤثرة.
- "hasMistakes": إذا وُجد خطأ في كلمة أو تشكيل أو نقص في حكم تجويدي.
- "unclearAudio": إذا كان التسجيل صامتاً أو ضوضاء أو تلاوة لآية أخرى.

يجب أن تكون الاستجابة بصيغة JSON صالحة فقط بدون أي نص خارجي وفق المخطط التالي:
{
  "recitationStatus": "matched" | "hasMistakes" | "unclearAudio",
  "statusDescription": "وصف أمين ومحدد لحالة التلاوة بالعربية",
  "overallScore": 85,
  "memorizationScore": 90,
  "pronunciationScore": 85,
  "tajweedScore": 80,
  "words": [
    {
      "index": 0,
      "textUthmani": "الكلمة",
      "status": "correct" | "mistake" | "missing" | "tajweedWarning" | "extra",
      "spokenText": "ما نطقه المستخدم فعلاً إن وُجد خطأ أو اختلاف",
      "correction": "النطق والتشكيل السليم أو تطبيق الحكم التجويدي الصحيح",
      "ruleTitle": "عنوان الخطأ أو الحكم التجويدي (مثل: قصر المد اللازم، خطأ تشكيل، عدم بيان القلقلة)",
      "ruleCategory": "صحة الحفظ | التشكيل والمخارج | أحكام التجويد",
      "advice": "توجيه عملي موجز يوضح كيفية الأداء الصحيح"
    }
  ],
  "tajweedNotes": [
    "ملاحظة تجويدية محددة بناءً على ما سُمع في التسجيل"
  ],
  "summaryFeedback": "خلاصة تقييمية أمينة وعملية بالعربية للمتعلم"
}
''';

    final requestBody = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': systemPrompt},
            {
              'inlineData': {
                'mimeType': mimeType,
                'data': base64Audio,
              }
            }
          ]
        }
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'temperature': 0.1,
      }
    };

    // Build ordered model attempt list (user selected model first, then modern fallbacks)
    final primaryModel = await getSelectedModel();
    final attemptModels = <String>[
      primaryModel,
      ...availableModels.where((m) => m != primaryModel),
    ];

    DioException? last404Error;

    for (final modelId in attemptModels) {
      final url = 'https://generativelanguage.googleapis.com/v1beta/models/$modelId:generateContent';
      try {
        final response = await _dio.post(
          url,
          data: requestBody,
          options: Options(headers: {'x-goog-api-key': apiKey}),
        );

        if (response.statusCode == 200 && response.data != null) {
          final candidates = response.data['candidates'] as List<dynamic>?;
          if (candidates == null || candidates.isEmpty) {
            throw const GeminiRecitationException('لم يقدم نموذج الذكاء الاصطناعي تقييماً للتسجيل.');
          }

          final firstCandidate = candidates.first as Map<String, dynamic>;
          final content = firstCandidate['content'] as Map<String, dynamic>?;
          final parts = content?['parts'] as List<dynamic>?;
          if (parts == null || parts.isEmpty) {
            final reason = firstCandidate['finishReason']?.toString() ?? '';
            throw GeminiRecitationException(
              'تعذر استخراج نتيجة التقييم من الاستجابة${reason.isNotEmpty ? " ($reason)" : ""}.',
            );
          }

          final rawJsonText = _stripJsonFences(parts.first['text'] as String);
          final Map<String, dynamic> parsed = jsonDecode(rawJsonText) as Map<String, dynamic>;

          final int overallScore = (parsed['overallScore'] as num?)?.toInt() ?? 0;
          final int memorizationScore = (parsed['memorizationScore'] as num?)?.toInt() ?? overallScore;
          final int pronunciationScore = (parsed['pronunciationScore'] as num?)?.toInt() ?? overallScore;
          final int tajweedScore = (parsed['tajweedScore'] as num?)?.toInt() ?? overallScore;

          final List<dynamic> rawWordsList = parsed['words'] as List<dynamic>? ?? [];
          final List<dynamic> tajweedNotesRaw = parsed['tajweedNotes'] as List<dynamic>? ?? [];
          final String statusStr = parsed['recitationStatus']?.toString().toLowerCase().trim() ?? '';
          final String statusDesc = parsed['statusDescription']?.toString().trim() ?? '';

          // Index map for safe alignment in case Gemini reordered or omitted an item
          final Map<int, Map<String, dynamic>> wordByIndex = {};
          for (int k = 0; k < rawWordsList.length; k++) {
            final item = rawWordsList[k];
            if (item is Map<String, dynamic>) {
              final idx = (item['index'] as num?)?.toInt() ?? k;
              wordByIndex.putIfAbsent(idx, () => item);
            }
          }

          final List<EvaluatedWord> evaluatedWords = [];
          for (int i = 0; i < canonicalWords.length; i++) {
            final defaultWord = canonicalWords[i];
            final item = wordByIndex[i] ?? (i < rawWordsList.length && rawWordsList[i] is Map<String, dynamic> ? rawWordsList[i] as Map<String, dynamic> : null);
            if (item != null) {
              evaluatedWords.add(EvaluatedWord.fromJson(item, i, defaultWord));
            } else {
              // Do not blindly mark skipped/missing indices as matched if status indicates issues
              final fallbackStatus = statusStr == 'unclearaudio'
                  ? WordStatus.missing
                  : WordStatus.correct;
              evaluatedWords.add(EvaluatedWord(
                index: i,
                textUthmani: defaultWord,
                textClean: defaultWord,
                status: fallbackStatus,
              ));
            }
          }

          // Include any extra words beyond canonical length if reported
          for (final item in rawWordsList) {
            if (item is Map<String, dynamic> && item['status']?.toString().toLowerCase() == 'extra') {
              final idx = (item['index'] as num?)?.toInt() ?? evaluatedWords.length;
              if (idx >= canonicalWords.length) {
                evaluatedWords.add(EvaluatedWord.fromJson(item, idx, item['spokenText']?.toString() ?? ''));
              }
            }
          }

          final correctCount = evaluatedWords.where((w) => w.status == WordStatus.correct).length;
          final notes = tajweedNotesRaw.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList();

          // Determine honest final status
          final bool hasAnyDefect = evaluatedWords.any((w) =>
              w.status == WordStatus.substituted ||
              w.status == WordStatus.missing ||
              w.status == WordStatus.needsAttention ||
              w.status == WordStatus.extra);

          RecitationStatus finalStatus;
          if (statusStr == 'unclearaudio' || overallScore < 40) {
            finalStatus = RecitationStatus.unclearAudio;
          } else if (statusStr == 'hasmistakes' || hasAnyDefect) {
            finalStatus = RecitationStatus.hasMistakes;
          } else {
            finalStatus = RecitationStatus.matched;
          }

          final String finalDesc = statusDesc.isNotEmpty
              ? statusDesc
              : switch (finalStatus) {
                  RecitationStatus.matched => 'تلاوة متقنة ومطابقة للحفظ والتشكيل وأحكام التجويد بفضل الله',
                  RecitationStatus.hasMistakes => 'توجد ملاحظات في التشكيل أو النطق أو التجويد تحتاج تصحيحاً',
                  RecitationStatus.unclearAudio => 'لم يتم التعرف على تلاوة الآية بوضوح في التسجيل',
                };

          final String summaryFeedback = (parsed['summaryFeedback']?.toString().trim().isNotEmpty == true)
              ? parsed['summaryFeedback'].toString().trim()
              : finalDesc;

          return RecitationEvaluationResult(
            surahNumber: surahNumber,
            ayahNumber: ayahNumber,
            ayahText: canonicalAyahText,
            words: evaluatedWords,
            totalScore: overallScore.clamp(0, 100),
            memorizationScore: memorizationScore.clamp(0, 100),
            pronunciationScore: pronunciationScore.clamp(0, 100),
            tajweedScore: tajweedScore.clamp(0, 100),
            correctWordsCount: correctCount,
            totalWordsCount: canonicalWords.length,
            tajweedNotes: notes,
            summaryFeedback: summaryFeedback,
            isAccurate: finalStatus == RecitationStatus.matched,
            status: finalStatus,
            statusDescription: finalDesc,
            strictness: strictness,
          );
        } else {
          throw GeminiRecitationException('فشل الاتصال بخدمة التقييم (رمز: ${response.statusCode})');
        }
      } on DioException catch (dioErr) {
        final status = dioErr.response?.statusCode;
        final apiMsg = _extractApiErrorMessage(dioErr.response?.data);
        if (status == 404) {
          last404Error = dioErr;
          if (kDebugMode) print('Model $modelId returned 404 ($apiMsg), trying next fallback...');
          continue;
        }
        if (dioErr.type == DioExceptionType.connectionTimeout ||
            dioErr.type == DioExceptionType.receiveTimeout ||
            dioErr.type == DioExceptionType.sendTimeout) {
          throw const GeminiRecitationException(
            'انتهت مهلة الاتصال بخدمة التقييم. تحقق من سرعة الإنترنت ثم أعد المحاولة.',
          );
        } else if (dioErr.type == DioExceptionType.connectionError) {
          throw const GeminiRecitationException(
            'تعذر الاتصال بخدمة التقييم. تحقق من اتصالك بالإنترنت واضغط إعادة المحاولة.',
          );
        } else if (status == 400 || status == 401 || status == 403) {
          throw GeminiRecitationException(
            'مفتاح Gemini API غير صالح أو انتهت صلاحيته${apiMsg != null ? " ($apiMsg)" : ""}. يرجى التحقق من المفتاح وتحديثه.',
            isApiKeyMissing: true,
          );
        } else if (status == 429) {
          throw const GeminiRecitationException(
            'تم تجاوز حد الطلبات المجاني مؤقتاً لـ Gemini API. انتظر دقيقة واحدة ثم أعد المحاولة.',
          );
        }
        throw GeminiRecitationException(
          'حدث خطأ في خدمة التقييم: ${apiMsg ?? dioErr.message ?? "تعذر إكمال الطلب"}',
        );
      } catch (e) {
        if (e is GeminiRecitationException) rethrow;
        throw GeminiRecitationException('حدث خطأ غير متوقع أثناء تقييم التلاوة: $e');
      }
    }

    final apiMsg = _extractApiErrorMessage(last404Error?.response?.data);
    throw GeminiRecitationException(
      'تعذر العثور على نموذج Gemini متاح لهذا المفتاح${apiMsg != null ? ": $apiMsg" : ""}. يمكنك تغيير النموذج من الإعدادات.',
    );
  }
}

final geminiRecitationServiceProvider = Provider<GeminiRecitationService>((ref) {
  return GeminiRecitationService();
});
