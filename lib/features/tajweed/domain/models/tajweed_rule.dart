class TajweedExample {
  final String text;
  final String surah;
  final int ayah;
  final String explanation;
  final String? highlightedPart;
  final String? audioUrl;

  const TajweedExample({
    required this.text,
    required this.surah,
    required this.ayah,
    required this.explanation,
    this.highlightedPart,
    this.audioUrl,
  });

  factory TajweedExample.fromJson(Map<String, dynamic> json) {
    return TajweedExample(
      text: (json['text'] ?? json['ayahText']) as String? ?? '',
      surah: (json['surah'] ?? json['surahName']) as String? ?? '',
      ayah: (json['ayah'] ?? json['ayahNumber']) as int? ?? 1,
      explanation: (json['explanation'] ?? json['ruleDetail'] ?? json['highlightedPart']) as String? ?? '',
      highlightedPart: json['highlightedPart'] as String?,
      audioUrl: json['audioUrl'] as String?,
    );
  }
}

class TajweedRule {
  final String id;
  final String name;
  final String category;
  final String shortSummary;
  final String description;
  final List<String> letters;
  final List<String> conditions;
  final List<String> levels;
  final String? howToPractice;
  final String? commonMistakes;
  final String color;
  final List<TajweedExample> examples;
  final String? audioSample;

  const TajweedRule({
    required this.id,
    required this.name,
    required this.category,
    this.shortSummary = '',
    required this.description,
    required this.letters,
    this.conditions = const [],
    this.levels = const [],
    this.howToPractice,
    this.commonMistakes,
    required this.color,
    required this.examples,
    this.audioSample,
  });

  static String _defaultColorForCategory(String? catId) {
    switch (catId) {
      case 'qalqalah':
        return '#0284C7';
      case 'ghunnah':
      case 'noon_sakinah':
      case 'meem_sakinah':
        return '#15803D';
      case 'mudood':
        return '#D84315';
      case 'idgham':
        return '#047857';
      case 'lamat':
      case 'tafkheem_tarqeeq':
        return '#85622C';
      case 'makharij_sifat':
        return '#1D4ED8';
      default:
        return '#0D3B2E';
    }
  }

  factory TajweedRule.fromJson(Map<String, dynamic> json) {
    final rawExamples = json['examples'] as List<dynamic>? ?? [];
    final parsedExamples = rawExamples
        .map((e) => TajweedExample.fromJson(e as Map<String, dynamic>))
        .toList();

    final rawLetters = json['letters'] as List<dynamic>? ?? [];
    final parsedLetters = rawLetters.map((l) => l.toString()).toList();

    final rawConditions = json['conditions'] as List<dynamic>? ?? [];
    final parsedConditions = rawConditions.map((c) => c.toString()).toList();

    final rawLevels = json['levels'] as List<dynamic>? ?? [];
    final parsedLevels = rawLevels.map((l) => l.toString()).toList();

    final catKey = json['category'] as String?;

    return TajweedRule(
      id: (json['id'] ?? '') as String,
      name: (json['name'] ?? json['title'] ?? '') as String,
      category: (json['categoryNameAr'] ?? json['category']) as String? ?? 'عام',
      shortSummary: json['shortSummary'] as String? ?? '',
      description: (json['description'] ?? json['fullDescription'] ?? json['shortSummary']) as String? ?? '',
      letters: parsedLetters,
      conditions: parsedConditions,
      levels: parsedLevels,
      howToPractice: json['howToPractice'] as String?,
      commonMistakes: json['commonMistakes'] as String?,
      color: json['color'] as String? ?? _defaultColorForCategory(catKey),
      examples: parsedExamples,
      audioSample: (json['audioSample'] ?? (rawExamples.isNotEmpty ? rawExamples.first['audioUrl'] : null)) as String?,
    );
  }
}
