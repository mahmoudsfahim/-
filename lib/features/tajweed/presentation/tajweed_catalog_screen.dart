import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import '../../../core/data/quran_data_provider.dart';
import '../../../core/services/quran_tajweed_api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/tajweed_parser.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/responsive_container.dart';
import '../../../core/widgets/state_views.dart';
import '../../mushaf/data/quran_repository.dart';
import '../domain/models/tajweed_rule.dart';
import 'tajweed_videos_view.dart';

class TajweedCatalogScreen extends ConsumerStatefulWidget {
  const TajweedCatalogScreen({super.key});

  @override
  ConsumerState<TajweedCatalogScreen> createState() => _TajweedCatalogScreenState();
}

class _TajweedCatalogScreenState extends ConsumerState<TajweedCatalogScreen> {
  int _activeTabIndex = 0; // 0 = أحكام التجويد، 1 = مكتبة دروس التجويد
  String _selectedCategory = 'الكل';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final Map<String, String> _cachedApiMarkups = {};

  final AudioPlayer _audioPlayer = AudioPlayer();
  StreamSubscription? _playerSub;
  String? _playingUrl;
  bool _isAudioLoading = false;
  bool _isAudioPlaying = false;

  @override
  void initState() {
    super.initState();
    _playerSub = _audioPlayer.playerStateStream.listen((state) {
      if (!mounted) return;
      final isBuffering = state.processingState == ProcessingState.loading ||
          state.processingState == ProcessingState.buffering;
      final isCompleted = state.processingState == ProcessingState.completed;
      setState(() {
        _isAudioLoading = isBuffering;
        _isAudioPlaying = state.playing && !isCompleted;
        if (isCompleted) {
          _playingUrl = null;
        }
      });
    });
  }

  Future<void> _toggleExampleAudio(String url) async {
    if (url.isEmpty) return;

    if (_playingUrl == url && (_isAudioPlaying || _isAudioLoading)) {
      await _audioPlayer.stop();
      if (mounted) {
        setState(() {
          _playingUrl = null;
          _isAudioPlaying = false;
          _isAudioLoading = false;
        });
      }
      return;
    }

    setState(() {
      _playingUrl = url;
      _isAudioLoading = true;
      _isAudioPlaying = false;
    });

    try {
      await _audioPlayer.stop();
      await _audioPlayer.setUrl(url);
      await _audioPlayer.play();
    } catch (_) {
      if (mounted) {
        setState(() {
          _playingUrl = null;
          _isAudioLoading = false;
          _isAudioPlaying = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر تشغيل المثال الصوتي. يرجى التحقق من الاتصال بالإنترنت.'),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _playerSub?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quranData = ref.watch(quranDataProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (quranData.isLoading && !quranData.isLoaded) {
      return Scaffold(
        appBar: AppBar(
          leading: const Center(child: BrandEmblemButton(size: 32)),
          title: const Text('أحكام التجويد الميسّرة'),
        ),
        body: const AppLoadingView(message: 'جاري تحميل أحكام التجويد...'),
      );
    }

    if (quranData.errorMessage != null && !quranData.isLoaded) {
      return Scaffold(
        appBar: AppBar(
          leading: const Center(child: BrandEmblemButton(size: 32)),
          title: const Text('أحكام التجويد الميسّرة'),
        ),
        body: AppErrorView(
          title: 'تعذر تحميل أحكام التجويد',
          message: quranData.errorMessage!,
          onRetry: () => ref.read(quranDataProvider.notifier).loadAll(),
        ),
      );
    }

    if (quranData.isLoaded && quranData.tajweedRules.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          leading: const Center(child: BrandEmblemButton(size: 32)),
          title: const Text('أحكام التجويد الميسّرة'),
        ),
        body: AppEmptyView(
          title: 'لا توجد أحكام تجويد',
          message: 'لم يتم العثور على أحكام التجويد المسجلة.',
          actionLabel: 'إعادة المحاولة',
          onAction: () => ref.read(quranDataProvider.notifier).loadAll(),
        ),
      );
    }

    final categories = ['الكل', ...quranData.tajweedRules.map((r) => r.category).toSet()];
    final normQuery = QuranRepository.normalizeArabic(_searchQuery);

    final filteredRules = quranData.tajweedRules.where((rule) {
      final matchesCategory = _selectedCategory == 'الكل' || rule.category == _selectedCategory;
      if (!matchesCategory) return false;
      if (normQuery.isEmpty) return true;

      final normName = QuranRepository.normalizeArabic(rule.name);
      final normDesc = QuranRepository.normalizeArabic(rule.description);
      final normCat = QuranRepository.normalizeArabic(rule.category);
      final normLetters = rule.letters.map(QuranRepository.normalizeArabic).join(' ');

      return normName.contains(normQuery) ||
          normDesc.contains(normQuery) ||
          normCat.contains(normQuery) ||
          normLetters.contains(normQuery);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        leading: const Center(child: BrandEmblemButton(size: 32)),
        title: const Text('أحكام التجويد الميسّرة'),
        actions: [
          IconButton(
            tooltip: 'مزامنة تلوين التجويد (AlQuran Cloud & Quran.com)',
            icon: const Icon(Icons.cloud_download_outlined),
            onPressed: () => _fetchLiveTajweedExamples(quranData.tajweedRules),
          ),
          IconButton(
            tooltip: 'تنبيه الأمانة العلمية',
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showDisclaimer(context),
          ),
        ],
      ),
      body: ResponsiveContainer(
        maxWidth: 880,
        padding: EdgeInsets.symmetric(
          horizontal: (ResponsiveContainer.adaptiveHorizontalPadding(
                    MediaQuery.sizeOf(context).width,
                  ) -
                  16)
              .clamp(0.0, 16.0),
        ),
        child: Column(
          children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment<int>(
                  value: 0,
                  icon: Icon(Icons.menu_book_rounded, size: 17),
                  label: Text('أحكام التجويد', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12.5)),
                ),
                ButtonSegment<int>(
                  value: 1,
                  icon: Icon(Icons.ondemand_video_rounded, size: 17),
                  label: Text('مكتبة دروس التجويد', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12.5)),
                ),
              ],
              selected: {_activeTabIndex},
              onSelectionChanged: (selection) {
                setState(() => _activeTabIndex = selection.first);
              },
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return AppColors.gold.withValues(alpha: 0.22);
                  }
                  return isDark ? const Color(0xFF1A2822) : Colors.white;
                }),
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return AppColors.adaptiveHeading(isDark);
                  }
                  return AppColors.adaptiveSecondaryText(isDark);
                }),
              ),
            ),
          ),
          if (_activeTabIndex == 1)
            const Expanded(child: TajweedVideosView())
          else ...[
            // Search Bar with normalized Arabic search
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'ابحث عن حكم، حرف، أو قاعدة تجويد...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (val) => setState(() => _searchQuery = val),
              ),
            ),

            // Categories Horizontal Scroll
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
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
                    backgroundColor: isDark ? const Color(0xFF1E2E28) : Colors.grey[200],
                    labelStyle: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected
                          ? AppColors.deepEmerald
                          : (isDark ? Colors.white70 : Colors.black87),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),

            // Rules List
            Expanded(
              child: filteredRules.isEmpty
                  ? const Center(
                      child: Text(
                        'لا توجد أحكام مطابقة لبحثك',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 16),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: filteredRules.length,
                      itemBuilder: (context, index) {
                        final rule = filteredRules[index];
                        return _buildRuleCard(context, rule, isDark);
                      },
                    ),
            ),
          ],
        ],
        ),
      ),
    );
  }

  Widget _buildRuleCard(BuildContext context, TajweedRule rule, bool isDark) {
    Color cardAccent;
    try {
      cardAccent = Color(int.parse(rule.color.replaceFirst('#', '0xFF')));
    } catch (_) {
      cardAccent = AppColors.gold;
    }
    final displayAccent = isDark && cardAccent.computeLuminance() < 0.15
        ? AppColors.goldLight
        : cardAccent;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: displayAccent.withValues(alpha: 0.35), width: 1.2),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: displayAccent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            rule.letters.isNotEmpty && rule.letters.first.length <= 3 ? rule.letters.first : 'ت',
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: displayAccent,
            ),
          ),
        ),
        title: Text(
          rule.name,
          style: const TextStyle(
            fontFamily: 'Amiri',
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          rule.category,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            color: AppColors.adaptiveSecondaryText(isDark),
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Divider(),
                Text(
                  rule.description,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13.5,
                    height: 1.65,
                  ),
                ),

                if (rule.conditions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'شروط الحكم وضوابطه:',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  ...rule.conditions.map(
                    (c) => Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('• ', style: TextStyle(color: displayAccent, fontWeight: FontWeight.bold)),
                          Expanded(child: Text(c, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, height: 1.5))),
                        ],
                      ),
                    ),
                  ),
                ],

                if (rule.levels.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'المراتب والأقسام:',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  ...rule.levels.map(
                    (l) => Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('◆ ', style: TextStyle(color: AppColors.gold, fontSize: 11)),
                          Expanded(child: Text(l, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, height: 1.5))),
                        ],
                      ),
                    ),
                  ),
                ],

                if (rule.letters.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'الحروف المعنية:',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: rule.letters.map((letter) {
                      return Chip(
                        label: Text(
                          letter,
                          style: const TextStyle(
                            fontFamily: 'Amiri',
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        backgroundColor: displayAccent.withValues(alpha: 0.12),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      );
                    }).toList(),
                  ),
                ],

                if (rule.examples.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'أمثلة تطبيقية مسموعة من القرآن:',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...rule.examples.map((ex) {
                    final audioUrl = ex.audioUrl ?? rule.audioSample;
                    final isCurrentAudio = audioUrl != null && _playingUrl == audioUrl;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.05) : AppColors.creamPaper,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isCurrentAudio
                              ? AppColors.gold
                              : displayAccent.withValues(alpha: 0.25),
                          width: isCurrentAudio ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildColorCodedExampleText(
                            ex: ex,
                            displayAccent: displayAccent,
                            isDark: isDark,
                          ),
                          if (ex.highlightedPart != null && ex.highlightedPart!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.gold.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'موضع الحكم: ${ex.highlightedPart}',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.adaptiveHeading(isDark),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            '${ex.surah} • آية ${ex.ayah} — ${ex.explanation}',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              color: AppColors.adaptiveSecondaryText(isDark),
                            ),
                          ),
                          if (audioUrl != null && audioUrl.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isCurrentAudio && _isAudioPlaying
                                      ? AppColors.gold
                                      : AppColors.deepEmerald,
                                  foregroundColor: isCurrentAudio && _isAudioPlaying
                                      ? AppColors.deepEmerald
                                      : Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                icon: isCurrentAudio && _isAudioLoading
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : Icon(
                                        isCurrentAudio && _isAudioPlaying ? Icons.stop : Icons.volume_up,
                                        size: 16,
                                      ),
                                label: Text(
                                  isCurrentAudio && _isAudioLoading
                                      ? 'جاري التحميل...'
                                      : (isCurrentAudio && _isAudioPlaying
                                          ? 'إيقاف الصوت'
                                          : 'استماع للنطق الصحيح'),
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold),
                                ),
                                onPressed: () => _toggleExampleAudio(audioUrl),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
                ],

                if (rule.howToPractice != null && rule.howToPractice!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.green.withValues(alpha: 0.25)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'طريقة التدرب العملي:',
                          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12, color: Colors.green),
                        ),
                        const SizedBox(height: 2),
                        Text(rule.howToPractice!, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, height: 1.5)),
                      ],
                    ),
                  ),
                ],

                if (rule.commonMistakes != null && rule.commonMistakes!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.orange.withValues(alpha: 0.25)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'أخطاء شائعة احذر منها:',
                          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12, color: Colors.orange),
                        ),
                        const SizedBox(height: 2),
                        Text(rule.commonMistakes!, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, height: 1.5)),
                      ],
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

  Widget _buildColorCodedExampleText({
    required TajweedExample ex,
    required Color displayAccent,
    required bool isDark,
  }) {
    final baseStyle = TextStyle(
      fontFamily: 'AmiriQuran',
      fontSize: 19,
      height: 1.8,
      fontWeight: FontWeight.bold,
      color: AppColors.adaptivePrimaryText(isDark),
    );

    final cachedMarkup = _cachedApiMarkups['${ex.surah}:${ex.ayah}'];
    if (cachedMarkup != null && cachedMarkup.isNotEmpty) {
      return Text.rich(
        TextSpan(
          children: TajweedParser.buildTextSpans(
            tajweedText: cachedMarkup,
            fallbackPlainText: ex.text,
            enableColors: true,
            isDark: isDark,
            baseStyle: baseStyle,
          ),
        ),
        textDirection: TextDirection.rtl,
      );
    }

    final highlights = (ex.highlightedPart ?? '')
        .split(RegExp(r'[،,*]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    if (highlights.isEmpty) {
      return Text(ex.text, style: baseStyle, textDirection: TextDirection.rtl);
    }

    final spans = <TextSpan>[];
    String remaining = ex.text;
    while (remaining.isNotEmpty) {
      int earliestIdx = -1;
      String? matched;
      for (final h in highlights) {
        final idx = remaining.indexOf(h);
        if (idx != -1 && (earliestIdx == -1 || idx < earliestIdx)) {
          earliestIdx = idx;
          matched = h;
        }
      }
      if (earliestIdx == -1 || matched == null) {
        spans.add(TextSpan(text: remaining, style: baseStyle));
        break;
      }
      if (earliestIdx > 0) {
        spans.add(TextSpan(text: remaining.substring(0, earliestIdx), style: baseStyle));
      }
      spans.add(
        TextSpan(
          text: matched,
          style: baseStyle.copyWith(
            color: displayAccent,
            backgroundColor: displayAccent.withValues(alpha: 0.14),
          ),
        ),
      );
      remaining = remaining.substring(earliestIdx + matched.length);
    }

    return Text.rich(
      TextSpan(children: spans),
      textDirection: TextDirection.rtl,
    );
  }

  Future<void> _fetchLiveTajweedExamples(List<TajweedRule> rules) async {
    final quranData = ref.read(quranDataProvider);
    final api = ref.read(quranTajweedApiProvider);
    int fetched = 0;
    for (final rule in rules.take(6)) {
      if (rule.examples.isEmpty) continue;
      final ex = rule.examples.first;
      final surah = quranData.surahs.where((s) => s.name == ex.surah).firstOrNull;
      if (surah == null) continue;
      final bundle = await api.getAyahTajweedBundle(surah.number, ex.ayah);
      if (bundle?.alQuranTajweedMarkup != null && mounted) {
        setState(() {
          _cachedApiMarkups['${ex.surah}:${ex.ayah}'] =
              bundle!.alQuranTajweedMarkup!;
        });
        fetched++;
      }
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            fetched > 0
                ? 'تم تحديث وحفظ $fetched أمثلة بتلوين التجويد الرسمي للعمل دون إنترنت'
                : 'الأمثلة المحلية مفعلة وجاهزة للعمل دون إنترنت',
          ),
        ),
      );
    }
  }

  void _showDisclaimer(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.verified, color: AppColors.gold),
            SizedBox(width: 8),
            Text('تنبيه الأمانة العلمية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'أحكام التجويد المعروضة مستمدة من متون التجويد المعتمدة (تحفة الأطفال والمقدمة الجزرية) برواية حفص عن عاصم من طريق الشاطبية.\n\nعلم التجويد يُؤخذ بالتلقي والمشافهة عن الشيوخ المتقنين، والتطبيق وسيلة مساعدة للضبط والتذكير.',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('حسناً', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
