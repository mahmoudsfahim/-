class TajweedVideo {
  final String id;
  final String youtubeId;
  final String title;
  final String sheikh;
  final String duration;
  final String category;
  final String description;
  final bool isCustom;

  const TajweedVideo({
    required this.id,
    required this.youtubeId,
    required this.title,
    required this.sheikh,
    required this.duration,
    required this.category,
    this.description = '',
    this.isCustom = false,
  });

  String get thumbnailUrl =>
      'https://img.youtube.com/vi/$youtubeId/hqdefault.jpg';

  factory TajweedVideo.fromJson(Map<String, dynamic> json) {
    return TajweedVideo(
      id: json['id'] as String? ?? '',
      youtubeId: json['youtubeId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      sheikh: json['sheikh'] as String? ?? 'الشيخ أيمن رشدي سويد',
      duration: json['duration'] as String? ?? '08:00',
      category: json['category'] as String? ?? 'عام',
      description: json['description'] as String? ?? '',
      isCustom: json['isCustom'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'youtubeId': youtubeId,
        'title': title,
        'sheikh': sheikh,
        'duration': duration,
        'category': category,
        'description': description,
        'isCustom': isCustom,
      };

  /// استخراج معرّف فيديو يوتيوب من رابط كامل أو معرّف مباشر
  static String? extractYoutubeId(String input) {
    final trimmed = input.trim();
    if (RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(trimmed)) {
      return trimmed;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    if (uri.host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
      final candidate = uri.pathSegments.first;
      return RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(candidate)
          ? candidate
          : null;
    }
    final vParam = uri.queryParameters['v'];
    if (vParam != null &&
        RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(vParam)) {
      return vParam;
    }
    for (final marker in const ['embed', 'shorts', 'live']) {
      final idx = uri.pathSegments.indexOf(marker);
      if (idx != -1 && idx + 1 < uri.pathSegments.length) {
        final candidate = uri.pathSegments[idx + 1];
        if (RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(candidate)) {
          return candidate;
        }
      }
    }
    return null;
  }
}
