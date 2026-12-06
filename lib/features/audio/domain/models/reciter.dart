class Reciter {
  final String id;
  final String name;
  final String riwayah;
  final String style;
  final String audioIdentifier;
  final String sourceName;
  final String bio;
  final String? sampleAyahUrl;
  final int? quranComId;

  const Reciter({
    required this.id,
    required this.name,
    required this.riwayah,
    required this.style,
    required this.audioIdentifier,
    required this.sourceName,
    required this.bio,
    this.sampleAyahUrl,
    this.quranComId,
  });

  factory Reciter.fromJson(Map<String, dynamic> json) {
    return Reciter(
      id: json['id'] as String,
      name: json['name'] as String,
      riwayah: json['riwayah'] as String? ?? 'حفص عن عاصم',
      style: json['style'] as String? ?? 'مرتل',
      audioIdentifier: json['audioIdentifier'] as String,
      sourceName: json['sourceName'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      sampleAyahUrl: json['sampleAyahUrl'] as String?,
      quranComId: json['quranComId'] as int?,
    );
  }

  static const Map<String, String> _islamicNetworkMirrors = {
    'husary': 'ar.husary',
    'husary_muallim': 'ar.husarymujawwad',
    'minshawy': 'ar.minshawi',
    'minshawy_teacher': 'ar.minshawi',
    'abdulbasit': 'ar.abdulbasitmurattal',
    'abdulbasit_mujawwad': 'ar.abdulsamad',
    'alafasy': 'ar.alafasy',
    'sudais': 'ar.abdurrahmaansudais',
    'shuraim': 'ar.saoodshuraym',
    'maher': 'ar.mahermuaiqly',
    'shatri': 'ar.shaatree',
    'ajamy': 'ar.ahmedajamy',
    'ghamdi': 'ar.saadghamdi',
    'hudhaify': 'ar.hudhaify',
    'basfar': 'ar.abdullahbasfar',
    'jibril': 'ar.muhammadjibreel',
    'ayyoub': 'ar.muhammadayyoub',
  };

  /// Helper to get the direct MP3 URL for an ayah (e.g. surah 1, ayah 1 -> "001001.mp3")
  String getAyahAudioUrl(int surahNumber, int ayahNumber) {
    final s = surahNumber.toString().padLeft(3, '0');
    final a = ayahNumber.toString().padLeft(3, '0');
    return 'https://everyayah.com/data/$audioIdentifier/$s$a.mp3';
  }

  /// Candidate URLs ordered from primary source to reliable mirrors for retry fallback
  List<String> getCandidateAudioUrls(
    int surahNumber,
    int ayahNumber, {
    int? globalAyahNumber,
  }) {
    final urls = <String>[getAyahAudioUrl(surahNumber, ayahNumber)];
    if (globalAyahNumber != null && globalAyahNumber > 0) {
      final edition = _islamicNetworkMirrors[id];
      if (edition != null) {
        urls.add(
          'https://cdn.islamic.network/quran/audio/128/$edition/$globalAyahNumber.mp3',
        );
      }
      urls.add(
        'https://cdn.islamic.network/quran/audio/64/${edition ?? 'ar.husary'}/$globalAyahNumber.mp3',
      );
    }
    return urls.toSet().toList();
  }
}
