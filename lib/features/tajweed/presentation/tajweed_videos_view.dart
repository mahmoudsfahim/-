import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../../core/services/admin_auth_service.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/models/tajweed_video.dart';

/// مكتبة دروس التجويد المرئية (YouTube) مع تصنيفات عربية ودعم إضافة دروس للمشرفين
class TajweedVideosView extends ConsumerStatefulWidget {
  const TajweedVideosView({super.key});

  @override
  ConsumerState<TajweedVideosView> createState() => _TajweedVideosViewState();
}

class _TajweedVideosViewState extends ConsumerState<TajweedVideosView> {
  static const String _customVideosKey = 'jood_admin_custom_tajweed_videos';

  List<TajweedVideo> _videos = const [];
  bool _isLoading = true;
  String _selectedCategory = 'الكل';

  @override
  void initState() {
    super.initState();
    _loadVideos();
  }

  Future<void> _loadVideos() async {
    try {
      final rawJson =
          await rootBundle.loadString('assets/data/tajweed_videos.json');
      final decoded = jsonDecode(rawJson) as List<dynamic>;
      final curated = decoded
          .map((e) => TajweedVideo.fromJson(e as Map<String, dynamic>))
          .toList();

      final prefs = await SharedPreferences.getInstance();
      final customRaw = prefs.getString(_customVideosKey);
      final List<TajweedVideo> custom = customRaw != null && customRaw.isNotEmpty
          ? (jsonDecode(customRaw) as List<dynamic>)
              .map((e) => TajweedVideo.fromJson(e as Map<String, dynamic>))
              .toList()
          : const [];

      if (mounted) {
        setState(() {
          _videos = [...custom, ...curated];
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveCustomVideo(TajweedVideo video) async {
    final updatedCustom = [
      video,
      ..._videos.where((v) => v.isCustom),
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _customVideosKey,
      jsonEncode(updatedCustom.map((v) => v.toJson()).toList()),
    );
    await _loadVideos();
  }

  Future<void> _deleteCustomVideo(TajweedVideo video) async {
    final updatedCustom =
        _videos.where((v) => v.isCustom && v.id != video.id).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _customVideosKey,
      jsonEncode(updatedCustom.map((v) => v.toJson()).toList()),
    );
    await _loadVideos();
  }

  void _openVideoPlayer(TajweedVideo video) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _TajweedVideoPlayerPage(video: video),
      ),
    );
  }

  Future<void> _showAddVideoDialog() async {
    final urlCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final sheikhCtrl = TextEditingController(text: 'د. أيمن رشدي سويد');
    final durationCtrl = TextEditingController(text: '10:00');
    const categories = [
      'المخارج الرئيسية',
      'مخارج الحلق واللسان',
      'النون والميم والغنة',
      'المدود والجوف',
      'الصفات والقلقلة',
    ];
    String selectedCategory = categories.first;
    String? errorMsg;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setModalState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(Icons.video_call_rounded, color: AppColors.gold),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'إضافة درس تجويد (أدمن)',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: urlCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'رابط فيديو يوتيوب أو Video ID',
                    hintText: 'https://youtu.be/...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: 'عنوان الدرس',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: sheikhCtrl,
                  decoration: InputDecoration(
                    labelText: 'اسم الشيخ / المعلم',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedCategory,
                  decoration: InputDecoration(
                    labelText: 'القسم',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: categories
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(
                            c,
                            style: const TextStyle(fontFamily: 'Cairo'),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedCategory = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: durationCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'المدة (مثال: 10:30)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMsg!,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      color: AppColors.errorRed,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.deepEmerald,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final ytId = YoutubePlayerController.convertUrlToId(urlCtrl.text) ??
                    TajweedVideo.extractYoutubeId(urlCtrl.text);
                if (ytId == null) {
                  setModalState(
                    () => errorMsg = 'يرجى إدخال رابط يوتيوب أو معرّف فيديو صحيح',
                  );
                  return;
                }
                final title = titleCtrl.text.trim();
                if (title.isEmpty) {
                  setModalState(() => errorMsg = 'يرجى إدخال عنوان الدرس');
                  return;
                }
                final newVid = TajweedVideo(
                  id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                  youtubeId: ytId,
                  title: title,
                  sheikh: sheikhCtrl.text.trim().isEmpty
                      ? 'درس مضاف'
                      : sheikhCtrl.text.trim(),
                  duration: durationCtrl.text.trim().isEmpty
                      ? '10:00'
                      : durationCtrl.text.trim(),
                  category: selectedCategory,
                  isCustom: true,
                );
                await _saveCustomVideo(newVid);
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
              },
              child: const Text('حفظ الدرس', style: TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAdmin = ref.watch(adminAuthProvider);

    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.gold),
      );
    }

    final categories = ['الكل', ..._videos.map((v) => v.category).toSet()];
    final filtered = _selectedCategory == 'الكل'
        ? _videos
        : _videos.where((v) => v.category == _selectedCategory).toList();

    return Column(
      children: [
        if (isAdmin)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.gold,
                  side: const BorderSide(color: AppColors.gold),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _showAddVideoDialog,
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text(
                  'إضافة درس يوتيوب جديد (وضع الأدمن)',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final cat = categories[index];
              final isSelected = cat == _selectedCategory;
              return ChoiceChip(
                label: Text(cat),
                selected: isSelected,
                onSelected: (val) {
                  if (val) setState(() => _selectedCategory = cat);
                },
                selectedColor: AppColors.gold,
                backgroundColor:
                    isDark ? const Color(0xFF1E2E28) : Colors.grey[200],
                labelStyle: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected
                      ? AppColors.deepEmerald
                      : (isDark ? Colors.white70 : Colors.black87),
                ),
              );
            },
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text(
                    'لا توجد دروس مرئية في هذا القسم حالياً',
                    style: TextStyle(fontFamily: 'Cairo'),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final video = filtered[index];
                    return _buildVideoCard(video, isDark, isAdmin);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildVideoCard(TajweedVideo video, bool isDark, bool isAdmin) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: AppColors.gold.withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      child: InkWell(
        onTap: () => _openVideoPlayer(video),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 132,
              height: 94,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    video.thumbnailUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: AppColors.primaryDarkGreen,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.ondemand_video_rounded,
                        color: AppColors.accentGoldLight,
                        size: 36,
                      ),
                    ),
                  ),
                  Container(
                    color: Colors.black.withValues(alpha: 0.25),
                    alignment: Alignment.center,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.gold.withValues(alpha: 0.9),
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: AppColors.deepEmerald,
                        size: 22,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        video.duration,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            video.category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.adaptiveHeading(isDark),
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (isAdmin && video.isCustom)
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: Colors.redAccent,
                            ),
                            onPressed: () => _deleteCustomVideo(video),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        height: 1.35,
                        color: AppColors.adaptivePrimaryText(isDark),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      video.sheikh,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: AppColors.adaptiveSecondaryText(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TajweedVideoPlayerPage extends StatefulWidget {
  final TajweedVideo video;

  const _TajweedVideoPlayerPage({required this.video});

  @override
  State<_TajweedVideoPlayerPage> createState() =>
      _TajweedVideoPlayerPageState();
}

class _TajweedVideoPlayerPageState extends State<_TajweedVideoPlayerPage> {
  YoutubePlayerController? _controller;
  StreamSubscription<YoutubePlayerValue>? _playerSub;
  String? _resolvedVideoId;
  bool _hasEmbedError = false;
  bool _isReady = false;

  @override
  void initState() {
    super.initState();
    _resolvedVideoId = YoutubePlayerController.convertUrlToId(widget.video.youtubeId) ??
        TajweedVideo.extractYoutubeId(widget.video.youtubeId);

    if (_resolvedVideoId != null) {
      final controller = YoutubePlayerController.fromVideoId(
        videoId: _resolvedVideoId!,
        autoPlay: true,
        params: const YoutubePlayerParams(
          showControls: true,
          showFullscreenButton: true,
          origin: 'https://www.youtube-nocookie.com',
        ),
      );
      _controller = controller;
      _playerSub = controller.stream.listen((value) {
        if (!mounted) return;
        if (value.hasError && !_hasEmbedError) {
          setState(() => _hasEmbedError = true);
        } else if (!_isReady &&
            (value.playerState == PlayerState.playing ||
                value.playerState == PlayerState.cued ||
                value.playerState == PlayerState.paused ||
                value.playerState == PlayerState.buffering)) {
          setState(() => _isReady = true);
        }
      });
    } else {
      _hasEmbedError = true;
    }
  }

  Future<void> _openOnYoutubeExternal() async {
    final id = _resolvedVideoId ?? widget.video.youtubeId;
    final uri = Uri.parse('https://www.youtube.com/watch?v=$id');
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح تطبيق يوتيوب أو المتصفح')),
        );
      }
    }
  }

  @override
  void dispose() {
    _playerSub?.cancel();
    _controller?.close();
    super.dispose();
  }

  Widget _buildVideoArea(bool isDark) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        color: const Color(0xFF0A1410),
        child: _hasEmbedError || _controller == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.ondemand_video_rounded,
                        color: AppColors.gold,
                        size: 40,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'تعذر تشغيل الفيديو مدمجاً (قد يمنع الناشر التضمين)',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: AppColors.deepEmerald,
                        ),
                        onPressed: _openOnYoutubeExternal,
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text(
                          'مشاهدة على يوتيوب',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  if (!_isReady)
                    const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: AppColors.gold),
                          SizedBox(height: 10),
                          Text(
                            'جاري تحميل درس التجويد...',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  YoutubePlayer(
                    controller: _controller!,
                    aspectRatio: 16 / 9,
                    backgroundColor: const Color(0xFF0A1410),
                  ),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.video.category,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 16),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildVideoArea(isDark),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.video.title,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppColors.adaptivePrimaryText(isDark),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.person_outline,
                        size: 16, color: AppColors.gold),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        widget.video.sheikh,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          color: AppColors.adaptiveHeading(isDark),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        widget.video.duration,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: AppColors.gold,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.adaptiveHeading(isDark),
                      side: BorderSide(color: AppColors.gold.withValues(alpha: 0.75)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: _openOnYoutubeExternal,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.gold),
                    label: const Text(
                      'مشاهدة على يوتيوب',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                if (widget.video.description.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 8),
                  Text(
                    widget.video.description,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13.5,
                      height: 1.65,
                      color: AppColors.adaptiveSecondaryText(isDark),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
