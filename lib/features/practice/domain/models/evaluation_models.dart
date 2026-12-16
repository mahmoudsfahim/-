enum WordStatus {
  correct,
  missing,
  substituted,
  extra,
  needsAttention,
}

enum RecitationStatus {
  matched,
  hasMistakes,
  unclearAudio,
}

enum EvaluationStrictness {
  beginner,
  intermediate,
  advanced,
}

extension EvaluationStrictnessInfo on EvaluationStrictness {
  String get shortLabel => switch (this) {
        EvaluationStrictness.beginner => 'مبتدئ',
        EvaluationStrictness.intermediate => 'متوسط',
        EvaluationStrictness.advanced => 'متقن',
      };

  String get subtitleBadge => switch (this) {
        EvaluationStrictness.beginner => 'كلمات فقط',
        EvaluationStrictness.intermediate => 'كلمات وتشكيل',
        EvaluationStrictness.advanced => 'مراجعة تفصيلية',
      };

  String get title => switch (this) {
        EvaluationStrictness.beginner => 'مبتدئ (كلمات فقط)',
        EvaluationStrictness.intermediate => 'متوسط (كلمات وتشكيل)',
        EvaluationStrictness.advanced => 'متقن (مطابقة وتوجيهات)',
      };

  String get description => switch (this) {
        EvaluationStrictness.beginner =>
          'يركز على حفظ الكلمات وتسلسلها دون التشديد على دقائق التشكيل أو التجويد.',
        EvaluationStrictness.intermediate =>
          'يراجع الكلمات والحركات التي تظهر في النص المفرّغ.',
        EvaluationStrictness.advanced =>
          'يراجع الكلمات والتشكيل بدقة أعلى ويعرض مواضع التجويد للتدريب. التقييم المحلي لا يقيس أزمنة المدود والغنن.',
      };

  String get storageKey => name;

  static EvaluationStrictness fromStorageKey(String? raw) => switch (raw) {
        'beginner' => EvaluationStrictness.beginner,
        'intermediate' => EvaluationStrictness.intermediate,
        'advanced' => EvaluationStrictness.advanced,
        _ => EvaluationStrictness.intermediate,
      };
}

class EvaluatedWord {
  final int index;
  final String textUthmani;
  final String textClean;
  final WordStatus status;
  final String? spokenText;
  final String? correction;
  final String? ruleTitle;
  final String? ruleCategory;
  final String? advice;
  final double confidence;

  const EvaluatedWord({
    required this.index,
    required this.textUthmani,
    required this.textClean,
    required this.status,
    this.spokenText,
    this.correction,
    this.ruleTitle,
    this.ruleCategory,
    this.advice,
    this.confidence = 0.95,
  });

  factory EvaluatedWord.fromJson(Map<String, dynamic> json, int idx, String defaultUthmani) {
    final statusStr = json['status']?.toString().toLowerCase().trim() ?? 'correct';
    WordStatus s;
    if (statusStr == 'mistake' || statusStr == 'substituted' || statusStr == 'error' || statusStr == 'wrong') {
      s = WordStatus.substituted;
    } else if (statusStr == 'missing' || statusStr == 'skipped' || statusStr == 'omitted') {
      s = WordStatus.missing;
    } else if (statusStr == 'tajweedwarning' || statusStr == 'tajweed_warning' || statusStr == 'needsattention' || statusStr == 'needs_attention' || statusStr == 'tajweed') {
      s = WordStatus.needsAttention;
    } else if (statusStr == 'extra' || statusStr == 'added') {
      s = WordStatus.extra;
    } else {
      s = WordStatus.correct;
    }

    return EvaluatedWord(
      index: idx,
      textUthmani: (json['textUthmani']?.toString().trim().isNotEmpty == true)
          ? json['textUthmani'].toString().trim()
          : defaultUthmani,
      textClean: json['textClean']?.toString() ?? defaultUthmani,
      status: s,
      spokenText: json['spokenText']?.toString(),
      correction: json['correction']?.toString(),
      ruleTitle: json['ruleTitle']?.toString(),
      ruleCategory: json['ruleCategory']?.toString(),
      advice: json['advice']?.toString(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.95,
    );
  }
}

class RecitationEvaluationResult {
  final int surahNumber;
  final int ayahNumber;
  final String ayahText;
  final List<EvaluatedWord> words;
  final int totalScore; // 0..100
  final int memorizationScore; // 0..100
  final int? pronunciationScore; // 0..100
  final int? tajweedScore; // 0..100
  final int correctWordsCount;
  final int totalWordsCount;
  final List<String> tajweedNotes;
  final String? summaryFeedback;
  final bool isAccurate;
  final RecitationStatus status;
  final String statusDescription;
  final EvaluationStrictness strictness;

  const RecitationEvaluationResult({
    required this.surahNumber,
    required this.ayahNumber,
    required this.ayahText,
    required this.words,
    required this.totalScore,
    int? memorizationScore,
    this.pronunciationScore,
    this.tajweedScore,
    required this.correctWordsCount,
    required this.totalWordsCount,
    required this.tajweedNotes,
    this.summaryFeedback,
    required this.isAccurate,
    this.status = RecitationStatus.matched,
    this.statusDescription = '',
    this.strictness = EvaluationStrictness.advanced,
  }) : memorizationScore = memorizationScore ?? totalScore;

  bool get hasAudioScores => pronunciationScore != null && tajweedScore != null;
  bool get canSave => status != RecitationStatus.unclearAudio;

  List<EvaluatedWord> get mistakesList => words
      .where((w) =>
          w.status == WordStatus.substituted ||
          w.status == WordStatus.missing ||
          w.status == WordStatus.needsAttention ||
          w.status == WordStatus.extra)
      .toList();

  List<EvaluatedWord> get tajweedAlertsList =>
      words.where((w) => w.status == WordStatus.needsAttention).toList();
}
