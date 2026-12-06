class Ayah {
  final int number; // 1..6236
  final int numberInSurah; // e.g. 1..7 for Fatihah
  final String text; // Uthmani text
  final int surahNumber;
  final String surahName;
  final int page;
  final int juz;
  final int hizbQuarter;
  final bool sajda;
  final String? tafseer;
  final String? tajweed;

  const Ayah({
    required this.number,
    required this.numberInSurah,
    required this.text,
    required this.surahNumber,
    required this.surahName,
    required this.page,
    required this.juz,
    required this.hizbQuarter,
    this.sajda = false,
    this.tafseer,
    this.tajweed,
  });

  factory Ayah.fromJson(Map<String, dynamic> json, {String? defaultSurahName}) {
    final surahData = json['surah'];
    final sNum = surahData is Map ? (surahData['number'] as int? ?? 1) : (json['surahNumber'] as int? ?? 1);
    final sName = surahData is Map ? (surahData['name'] as String? ?? '') : (defaultSurahName ?? json['surahName'] as String? ?? '');

    return Ayah(
      number: json['number'] as int? ?? 0,
      numberInSurah: json['numberInSurah'] as int? ?? 0,
      text: json['text'] as String? ?? '',
      surahNumber: sNum,
      surahName: sName,
      page: json['page'] as int? ?? 1,
      juz: json['juz'] as int? ?? 1,
      hizbQuarter: json['hizbQuarter'] as int? ?? 1,
      sajda: json['sajda'] is bool ? json['sajda'] as bool : (json['sajda'] == 1),
      tafseer: json['tafseer'] as String?,
      tajweed: json['tajweed'] as String?,
    );
  }

  Ayah copyWith({String? tafseer, String? tajweed}) {
    return Ayah(
      number: number,
      numberInSurah: numberInSurah,
      text: text,
      surahNumber: surahNumber,
      surahName: surahName,
      page: page,
      juz: juz,
      hizbQuarter: hizbQuarter,
      sajda: sajda,
      tafseer: tafseer ?? this.tafseer,
      tajweed: tajweed ?? this.tajweed,
    );
  }

  Map<String, dynamic> toJson() => {
    'number': number,
    'numberInSurah': numberInSurah,
    'text': text,
    'surahNumber': surahNumber,
    'surahName': surahName,
    'page': page,
    'juz': juz,
    'hizbQuarter': hizbQuarter,
    'sajda': sajda,
    'tafseer': tafseer,
    'tajweed': tajweed,
  };
}

class MushafPageData {
  final int pageNumber;
  final List<Ayah> ayahs;
  final String primarySurahName;
  final int juzNumber;

  const MushafPageData({
    required this.pageNumber,
    required this.ayahs,
    required this.primarySurahName,
    required this.juzNumber,
  });

  factory MushafPageData.fromJson(Map<String, dynamic> json) {
    return MushafPageData(
      pageNumber: json['pageNumber'] as int? ?? 1,
      ayahs: (json['ayahs'] as List<dynamic>? ?? [])
          .map((a) => Ayah.fromJson(a as Map<String, dynamic>))
          .toList(),
      primarySurahName: json['primarySurahName'] as String? ?? '',
      juzNumber: json['juzNumber'] as int? ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
    'pageNumber': pageNumber,
    'ayahs': ayahs.map((a) => a.toJson()).toList(),
    'primarySurahName': primarySurahName,
    'juzNumber': juzNumber,
  };
}
