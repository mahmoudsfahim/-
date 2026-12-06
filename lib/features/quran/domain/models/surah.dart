class Surah {
  final int number;
  final String name;
  final String transliteration;
  final String englishName;
  final String revelationType;
  final int numberOfAyahs;
  final int juzNumber;
  final int pageNumber;
  final bool bismillahPre;

  const Surah({
    required this.number,
    required this.name,
    required this.transliteration,
    required this.englishName,
    required this.revelationType,
    required this.numberOfAyahs,
    required this.juzNumber,
    required this.pageNumber,
    required this.bismillahPre,
  });

  factory Surah.fromJson(Map<String, dynamic> json) {
    return Surah(
      number: json['number'] as int,
      name: json['name'] as String,
      transliteration: json['transliteration'] as String? ?? '',
      englishName: json['englishName'] as String? ?? '',
      revelationType: json['revelationType'] as String? ?? 'مكية',
      numberOfAyahs: json['numberOfAyahs'] as int? ?? 0,
      juzNumber: json['juzNumber'] as int? ?? 1,
      pageNumber: json['pageNumber'] as int? ?? 1,
      bismillahPre: json['bismillahPre'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'number': number,
    'name': name,
    'transliteration': transliteration,
    'englishName': englishName,
    'revelationType': revelationType,
    'numberOfAyahs': numberOfAyahs,
    'juzNumber': juzNumber,
    'pageNumber': pageNumber,
    'bismillahPre': bismillahPre,
  };
}

class Juz {
  final int number;
  final String name;
  final int startPage;
  final String startAyahDesc;

  const Juz({
    required this.number,
    required this.name,
    required this.startPage,
    required this.startAyahDesc,
  });

  factory Juz.fromJson(Map<String, dynamic> json) {
    return Juz(
      number: json['number'] as int,
      name: json['name'] as String,
      startPage: json['startPage'] as int? ?? 1,
      startAyahDesc: json['startAyahDesc'] as String? ?? '',
    );
  }
}
