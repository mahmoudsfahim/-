import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:super_clipboard/super_clipboard.dart';
import '../../../../core/data/database_helper.dart';
import '../../../../core/services/audio_player_service.dart';
import '../../../../core/services/user_progress_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/tajweed_parser.dart';
import '../../../../core/widgets/vibrant_buttons.dart';
import '../../../settings/presentation/settings_screen.dart';
import '../../data/quran_repository.dart';
import '../../domain/models/ayah.dart';
import 'mushaf_wahy_widgets.dart';

class AyahActionSheet extends ConsumerStatefulWidget {
  final Ayah ayah;
  final List<Ayah> pageAyahs;

  const AyahActionSheet({
    super.key,
    required this.ayah,
    required this.pageAyahs,
  });

  @override
  ConsumerState<AyahActionSheet> createState() => _AyahActionSheetState();
}

class _AyahActionSheetState extends ConsumerState<AyahActionSheet> {
  String? _tafseerText;
  bool _isLoadingTafseer = false;
  List<Map<String, String>>? _vocabulary;
  bool _hasVocabulary = false;
  String? _ayahNote;

  @override
  void initState() {
    super.initState();
    _checkVocabulary();
    _loadAyahNote();
  }

  Future<void> _loadAyahNote() async {
    final row = await DatabaseHelper.instance.getAyahNote(
      widget.ayah.surahNumber,
      widget.ayah.numberInSurah,
    );
    if (mounted && row != null) {
      setState(() {
        _ayahNote = row['note_text'] as String?;
      });
    }
  }

  void _checkVocabulary() async {
    final vocab = await ref
        .read(quranRepositoryProvider)
        .getAyahVocabulary(widget.ayah.surahNumber, widget.ayah.numberInSurah);
    if (mounted && vocab != null && vocab.isNotEmpty) {
      setState(() {
        _vocabulary = vocab;
        _hasVocabulary = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = MushafPaperPalette.of(ref.watch(mushafPaperThemeProvider));
    final isDark = palette.isDark;
    final tajweedColorsEnabled = ref.watch(tajweedColorsEnabledProvider);
    final audioState = ref.watch(quranAudioProvider);
    final audioNotifier = ref.read(quranAudioProvider.notifier);
    final savedProgress = audioState.savedProgress;
    final tajweedSpots = (widget.ayah.tajweed != null && widget.ayah.tajweed!.isNotEmpty)
        ? TajweedParser.extractWordRules(widget.ayah.tajweed!)
        : const <ExtractedTajweedSpot>[];

    return MushafSheetThemeScope(
      palette: palette,
      child: DraggableScrollableSheet(
      initialChildSize: 0.6,
      maxChildSize: 0.85,
      minChildSize: 0.4,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: palette.surfaceBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: palette.surfaceBorder, width: 1.5)),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, -4)),
            ],
          ),
          child: ListView(
            controller: scrollController,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.gold.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                            ),
                            child: Text(
                              'سورة ${widget.ayah.surahName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: AppColors.gold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'آية ${widget.ayah.numberInSurah}',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            color: isDark ? Colors.white70 : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Ayah Text Box (Respects Dark Mode & Tajweed Colors)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.3)),
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '﴿ ',
                        style: TextStyle(
                          fontFamily: 'AmiriQuran',
                          fontSize: 22,
                          height: 2.0,
                          color: AppColors.adaptivePrimaryText(isDark),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      ...TajweedParser.buildTextSpans(
                        tajweedText: widget.ayah.tajweed,
                        fallbackPlainText: widget.ayah.text,
                        enableColors: tajweedColorsEnabled,
                        isDark: isDark,
                        baseStyle: TextStyle(
                          fontFamily: 'AmiriQuran',
                          fontSize: 22,
                          height: 2.0,
                          color: AppColors.adaptivePrimaryText(isDark),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      TextSpan(
                        text: ' ﴾',
                        style: TextStyle(
                          fontFamily: 'AmiriQuran',
                          fontSize: 22,
                          height: 2.0,
                          color: AppColors.adaptivePrimaryText(isDark),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                ),
              ),
              const SizedBox(height: 16),

              // Primary Actions: 4 Quran Audio Playback Modes + Practice + Direct Copy Options
              Row(
                children: [
                  Expanded(
                    child: VibrantGradientButton.emerald(
                      label: 'هذه الآية فقط',
                      icon: Icons.looks_one_outlined,
                      iconSize: 20,
                      borderRadius: 12,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        audioNotifier.playSingleAyah(widget.ayah);
                        Navigator.pop(context);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: VibrantGradientButton.gold(
                      label: 'تسميع الآية',
                      icon: Icons.mic_rounded,
                      iconSize: 20,
                      borderRadius: 12,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      onPressed: () {
                        Navigator.pop(context);
                        context.go(
                          '/practice?surah=${widget.ayah.surahNumber}&ayah=${widget.ayah.numberInSurah}',
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: VibrantGradientButton.goldOutline(
                  label:
                      'استكمال سورة ${widget.ayah.surahName} من آية ${widget.ayah.numberInSurah}',
                  icon: Icons.playlist_play_rounded,
                  iconSize: 21,
                  borderRadius: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.pop(context);
                    audioNotifier.playSurahFromAyah(widget.ayah);
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        side: BorderSide(color: palette.surfaceBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        Navigator.pop(context);
                        audioNotifier.playFullSurah(widget.ayah.surahNumber);
                      },
                      icon: Icon(Icons.replay_rounded, size: 17, color: palette.ornamentColor),
                      label: Text(
                        'تشغيل السورة كاملة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: palette.textColor,
                        ),
                      ),
                    ),
                  ),
                  if (savedProgress != null) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          side: BorderSide(color: palette.surfaceBorder),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          Navigator.pop(context);
                          audioNotifier.resumeLastListening();
                        },
                        icon: Icon(Icons.restore_rounded, size: 17, color: palette.ornamentColor),
                        label: Text(
                          'آخر توقف (${savedProgress.surahName}: ${savedProgress.ayahInSurah})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: palette.textColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              // Direct Copy Buttons Row (بالتشكيل / بدون تشكيل)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        side: BorderSide(color: AppColors.gold.withValues(alpha: 0.55)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => copyAyahWithFeedback(
                        context,
                        widget.ayah,
                        withDiacritics: true,
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 17, color: AppColors.gold),
                      label: Text(
                        'نسخ بالتشكيل',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: palette.textColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        side: BorderSide(color: palette.surfaceBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => copyAyahWithFeedback(
                        context,
                        widget.ayah,
                        withDiacritics: false,
                      ),
                      icon: Icon(Icons.notes_rounded, size: 17, color: palette.ornamentColor),
                      label: Text(
                        'نسخ بدون تشكيل',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: palette.textColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Secondary Actions
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.menu_book, color: AppColors.gold),
                title: const Text('التفسير الميسّر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                subtitle: _isLoadingTafseer
                    ? const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: LinearProgressIndicator(minHeight: 2),
                      )
                    : (_tafseerText != null
                        ? Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              _tafseerText!,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                height: 1.6,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                            ),
                          )
                        : const Text('اضغط لتحميل وقراءة التفسير المعتمد', style: TextStyle(fontFamily: 'Cairo', fontSize: 12))),
                onTap: _fetchTafseer,
              ),
              if (tajweedSpots.isNotEmpty) ...[
                const Divider(),
                Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    leading: const Icon(Icons.auto_awesome, color: AppColors.gold),
                    title: const Text('أحكام التجويد في هذه الآية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    subtitle: Text('رصد ${tajweedSpots.length} مواضع تجويدية لتلاوة متقنة', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                    children: tajweedSpots.map((spot) {
                      final col = spot.rule.colorForTheme(isDark);
                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E2E27) : const Color(0xFFF7F5EE),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: col.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: col.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                spot.word,
                                style: TextStyle(
                                  fontFamily: 'AmiriQuran',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: col,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    spot.rule.title,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: col,
                                    ),
                                  ),
                                  Text(
                                    spot.rule.explanation,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      color: isDark ? Colors.white70 : Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
              if (_hasVocabulary && _vocabulary != null) ...[
                const Divider(),
                Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    leading: const Icon(Icons.spellcheck, color: AppColors.gold),
                    title: const Text('معاني المفردات والكلمات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    subtitle: Text('${_vocabulary!.length} كلمات مفسرة لهذه الآية', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                    children: _vocabulary!.map((v) => Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E2E27) : const Color(0xFFF7F5EE),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.gold.withValues(alpha: 0.2)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${v['word']}: ',
                            style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.adaptiveHeading(isDark)),
                          ),
                          Expanded(
                            child: Text(
                              v['meaning'] ?? '',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: isDark ? Colors.white70 : Colors.black87),
                            ),
                          ),
                        ],
                      ),
                    )).toList(),
                  ),
                ),
              ],
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  ref.watch(userProgressProvider).bookmarks.any(
                        (b) => b.surahNumber == widget.ayah.surahNumber && b.ayahNumber == widget.ayah.numberInSurah,
                      )
                      ? Icons.bookmark
                      : Icons.bookmark_border,
                  color: AppColors.gold,
                ),
                title: Text(
                  ref.watch(userProgressProvider).bookmarks.any(
                        (b) => b.surahNumber == widget.ayah.surahNumber && b.ayahNumber == widget.ayah.numberInSurah,
                      )
                      ? 'إزالة الإشارة المرجعية'
                      : 'حفظ كإشارة مرجعية',
                  style: const TextStyle(fontFamily: 'Cairo'),
                ),
                onTap: () {
                  final isBm = ref.read(userProgressProvider).bookmarks.any(
                        (b) => b.surahNumber == widget.ayah.surahNumber && b.ayahNumber == widget.ayah.numberInSurah,
                      );
                  ref.read(userProgressProvider.notifier).toggleBookmark(
                        surahNumber: widget.ayah.surahNumber,
                        surahName: widget.ayah.surahName,
                        ayahNumber: widget.ayah.numberInSurah,
                        pageNumber: widget.ayah.page,
                        ayahText: widget.ayah.text,
                      );
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(isBm ? 'تمت إزالة الإشارة المرجعية' : 'تم حفظ الإشارة المرجعية بنجاح')),
                  );
                },
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  (_ayahNote != null && _ayahNote!.isNotEmpty)
                      ? Icons.edit_note_rounded
                      : Icons.note_add_outlined,
                  color: AppColors.gold,
                ),
                title: Text(
                  (_ayahNote != null && _ayahNote!.isNotEmpty)
                      ? 'ملاحظتي على الآية'
                      : 'إضافة ملاحظة أو تدبّر',
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                ),
                subtitle: (_ayahNote != null && _ayahNote!.isNotEmpty)
                    ? Text(
                        _ayahNote!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                      )
                    : const Text(
                        'احفظ خواطرك وملاحظات الحفظ محلياً بدون إنترنت',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11),
                      ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: AppColors.gold),
                onTap: () => _showNoteEditorDialog(palette),
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.copy_all_outlined, color: AppColors.gold),
                title: const Text(
                  'نسخ ومشاركة الآية',
                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'نص بالتشكيل، بدون تشكيل، أو بطاقة صورة',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 11),
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: AppColors.gold),
                onTap: () {
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  final rootCtx = Navigator.of(context, rootNavigator: true).context;
                  Navigator.pop(context);
                  _showCopyOptionsDialog(rootCtx, messenger: messenger);
                },
              ),
            ],
          ),
        );
      },
      ),
    );
  }

  void _showSnackBarSafe(
    ScaffoldMessengerState? messenger,
    BuildContext fallbackContext,
    String text,
  ) {
    final target = (messenger != null && messenger.mounted)
        ? messenger
        : ScaffoldMessenger.maybeOf(fallbackContext);
    target?.showSnackBar(SnackBar(content: Text(text)));
  }

  void _showCopyOptionsDialog(BuildContext hostContext, {ScaffoldMessengerState? messenger}) {
    final cardFormattedText =
        '✨ ﴿ ${widget.ayah.text} ﴾ ✨\n\n'
        '📖 [سورة ${widget.ayah.surahName} - الآية ${widget.ayah.numberInSurah}]\n'
        '۞ تطبيق جَوِّدْ لإتقان القرآن الكريم ۞';

    showModalBottomSheet(
      context: hostContext,
      useRootNavigator: true,
      isScrollControlled: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      backgroundColor: MushafPaperPalette.of(ref.read(mushafPaperThemeProvider)).surfaceBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return MushafSheetThemeScope(
          palette: MushafPaperPalette.of(ref.read(mushafPaperThemeProvider)),
          child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'نسخ ومشاركة الآية',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.text_format, color: AppColors.deepEmerald),
                  title: const Text('نسخ بالتشكيل', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  subtitle: const Text('نص الآية بالرسم العثماني وعلامات الضبط', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                  onTap: () {
                    Clipboard.setData(ClipboardData(
                      text: formatAyahForCopy(widget.ayah, withDiacritics: true),
                    ));
                    Navigator.pop(ctx);
                    HapticFeedback.lightImpact();
                    _showSnackBarSafe(messenger, hostContext, 'تم نسخ الآية بنجاح (بالتشكيل)');
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.format_clear, color: AppColors.deepEmerald),
                  title: const Text('نسخ بدون تشكيل', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  subtitle: const Text('نص مبسط مجرد من الحركات لسهولة البحث والمراسلة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                  onTap: () {
                    Clipboard.setData(ClipboardData(
                      text: formatAyahForCopy(widget.ayah, withDiacritics: false),
                    ));
                    Navigator.pop(ctx);
                    HapticFeedback.lightImpact();
                    _showSnackBarSafe(messenger, hostContext, 'تم نسخ الآية بنجاح (بدون تشكيل)');
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.auto_awesome_outlined, color: AppColors.deepEmerald),
                  title: const Text(
                    'نسخ نص منسّق (مع اسم السورة ورقم الآية)',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('الآية مع اسم السورة وتنسيق جاهز للنشر', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: cardFormattedText));
                    Navigator.pop(ctx);
                    _showSnackBarSafe(messenger, hostContext, 'تم نسخ البطاقة النصية إلى الحافظة');
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.photo_outlined, color: AppColors.gold),
                  title: const Text(
                    'معاينة ونسخ / مشاركة كصورة (PNG)',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('توليد بطاقة PNG عالية الدقة لنسخها أو مشاركتها', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showCardPreviewDialog(hostContext, messenger: messenger);
                  },
                ),
              ],
            ),
          ),
          ),
        );
      },
    );
  }

  static const MethodChannel _imageChannel =
      MethodChannel('com.jood.quran/image_actions');

  Future<Uint8List?> _renderCardPngDirectly() async {
    try {
      const double cardWidth = 1080.0;
      const double pad = 72.0;
      const double innerWidth = cardWidth - (pad * 2);

      final headerPainter = TextPainter(
        text: TextSpan(
          text: 'سورة ${widget.ayah.surahName} • آية ${widget.ayah.numberInSurah}',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 34,
            fontWeight: FontWeight.bold,
            color: AppColors.accentGoldLight,
          ),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(maxWidth: innerWidth - 48);

      final ayahPainter = TextPainter(
        text: TextSpan(
          text: '﴿ ${widget.ayah.text} ﴾',
          style: const TextStyle(
            fontFamily: 'UthmanicHafs',
            fontSize: 58,
            height: 1.9,
            color: Colors.white,
          ),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(maxWidth: innerWidth - 24);

      final footerPainter = TextPainter(
        text: const TextSpan(
          text: 'تطبيق جَوِّدْ القرآني',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 30,
            fontWeight: FontWeight.bold,
            color: AppColors.gold,
          ),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(maxWidth: innerWidth);

      final double pillHeight = headerPainter.height + 24;
      final double cardHeight =
          pad + pillHeight + 48 + ayahPainter.height + 48 + footerPainter.height + pad;

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        Rect.fromLTWH(0, 0, cardWidth, cardHeight),
      );

      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, cardWidth, cardHeight),
        const Radius.circular(40),
      );
      canvas.drawRRect(
        bgRect,
        Paint()..color = const Color(0xFF0D3B2E),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(6, 6, cardWidth - 12, cardHeight - 12),
          const Radius.circular(36),
        ),
        Paint()
          ..color = AppColors.gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6,
      );

      final double pillWidth = (headerPainter.width + 64).clamp(220.0, innerWidth);
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          (cardWidth - pillWidth) / 2,
          pad,
          pillWidth,
          pillHeight,
        ),
        const Radius.circular(24),
      );
      canvas.drawRRect(
        pillRect,
        Paint()..color = AppColors.gold.withValues(alpha: 0.2),
      );
      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = AppColors.gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );

      headerPainter.paint(
        canvas,
        Offset((cardWidth - headerPainter.width) / 2, pad + 12),
      );

      final double ayahTop = pad + pillHeight + 48;
      ayahPainter.paint(
        canvas,
        Offset((cardWidth - ayahPainter.width) / 2, ayahTop),
      );

      final double footerTop = ayahTop + ayahPainter.height + 48;
      footerPainter.paint(
        canvas,
        Offset((cardWidth - footerPainter.width) / 2, footerTop),
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(
        cardWidth.ceil(),
        cardHeight.ceil(),
      );
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return byteData?.buffer.asUint8List();
    } catch (e, st) {
      debugPrint('AyahCard _renderCardPngDirectly error: $e\n$st');
      return null;
    }
  }

  Future<Uint8List?> _captureCardPngBytes(GlobalKey boundaryKey) async {
    try {
      final initialObj = boundaryKey.currentContext?.findRenderObject();
      if (initialObj is RenderRepaintBoundary) {
        if (initialObj.debugNeedsPaint) {
          await WidgetsBinding.instance.endOfFrame;
        }
        for (final ratio in const [2.5, 1.5]) {
          try {
            final ui.Image image = await initialObj.toImage(pixelRatio: ratio);
            final ByteData? byteData =
                await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            if (byteData != null && byteData.lengthInBytes > 0) {
              return byteData.buffer.asUint8List();
            }
          } catch (e) {
            debugPrint('AyahCard toImage(pixelRatio: $ratio) failed: $e');
          }
        }
      }
    } catch (e, st) {
      debugPrint('AyahCard _captureCardPngBytes boundary error: $e\n$st');
    }
    return _renderCardPngDirectly();
  }

  Future<String> _saveTempCardImage(Uint8List pngBytes) async {
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/jood_ayah_${widget.ayah.surahNumber}_${widget.ayah.numberInSurah}.png';
    final file = File(path);
    await file.writeAsBytes(pngBytes, flush: true);
    return path;
  }

  Rect? _safeShareOrigin(BuildContext context) {
    final renderBox = context.findRenderObject();
    if (renderBox is RenderBox && renderBox.hasSize) {
      final offset = renderBox.localToGlobal(Offset.zero);
      if (renderBox.size.width > 0 && renderBox.size.height > 0) {
        return offset & renderBox.size;
      }
    }
    return null;
  }

  void _notifyMessenger(ScaffoldMessengerState? messenger, String text) {
    if (messenger != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _sharePngBytes({
    required Uint8List pngBytes,
    Rect? shareOrigin,
  }) async {
    final fileName =
        'jood_ayah_${widget.ayah.surahNumber}_${widget.ayah.numberInSurah}.png';
    final shareText =
        'سورة ${widget.ayah.surahName} - الآية ${widget.ayah.numberInSurah}';

    if (Platform.isAndroid) {
      try {
        final shared = await _imageChannel.invokeMethod<bool>('shareImage', {
          'bytes': pngBytes,
          'fileName': fileName,
          'text': shareText,
        });
        if (shared == true) return;
      } catch (e) {
        debugPrint('Native shareImage channel failed, trying SharePlus: $e');
      }
    }

    final tempPath = await _saveTempCardImage(pngBytes);
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            tempPath,
            mimeType: 'image/png',
            name: fileName,
          ),
        ],
        text: shareText,
        sharePositionOrigin: shareOrigin,
      ),
    );
  }

  void _showCardPreviewDialog(BuildContext parentContext, {ScaffoldMessengerState? messenger}) {
    final GlobalKey cardBoundaryKey = GlobalKey();
    final resolvedMessenger = (messenger != null && messenger.mounted)
        ? messenger
        : ScaffoldMessenger.maybeOf(parentContext);
    final cardFormattedText =
        '✨ ﴿ ${widget.ayah.text} ﴾ ✨\n\n'
        '📖 [سورة ${widget.ayah.surahName} - الآية ${widget.ayah.numberInSurah}]\n'
        '۞ تطبيق جَوِّدْ لإتقان القرآن الكريم ۞';

    bool isBusy = false;

    showDialog(
      context: parentContext,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            Future<void> handleCopyImage() async {
              if (isBusy) return;
              final shareOrigin = _safeShareOrigin(ctx);
              // Capture BEFORE triggering spinner rebuild so the boundary is already painted
              final pngBytes = await _captureCardPngBytes(cardBoundaryKey);
              if (!ctx.mounted) return;
              setDialogState(() => isBusy = true);

              try {
                if (pngBytes == null) {
                  throw Exception('تعذر تحويل البطاقة إلى صورة PNG');
                }

                bool copiedToClipboard = false;
                final fileName =
                    'jood_ayah_${widget.ayah.surahNumber}_${widget.ayah.numberInSurah}.png';
                if (Platform.isAndroid) {
                  try {
                    final nativeCopied = await _imageChannel.invokeMethod<bool>(
                      'copyImageToClipboard',
                      {
                        'bytes': pngBytes,
                        'fileName': fileName,
                      },
                    );
                    copiedToClipboard = nativeCopied == true;
                  } catch (nativeErr) {
                    debugPrint('Native Android clipboard image copy failed: $nativeErr');
                    copiedToClipboard = false;
                  }
                }

                if (!copiedToClipboard) {
                  try {
                    final clipboard = SystemClipboard.instance;
                    if (clipboard != null) {
                      final item = DataWriterItem(suggestedName: fileName);
                      item.add(Formats.png(pngBytes));
                      await clipboard.write([item]);
                      copiedToClipboard = true;
                    }
                  } catch (clipErr, clipSt) {
                    debugPrint('super_clipboard PNG copy unsupported/failed, falling back to share: $clipErr\n$clipSt');
                    copiedToClipboard = false;
                  }
                }

                if (copiedToClipboard) {
                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  _notifyMessenger(
                    resolvedMessenger,
                    'تم نسخ الآية كصورة إلى الحافظة بنجاح',
                  );
                  return;
                }

                // Fallback to native Android/iOS Share sheet when OS clipboard rejects binary PNG
                await _sharePngBytes(pngBytes: pngBytes, shareOrigin: shareOrigin);
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                _notifyMessenger(
                  resolvedMessenger,
                  'تم تجهيز صورة الآية للمشاركة والحفظ',
                );
              } catch (e, st) {
                debugPrint('handleCopyImage error: $e\n$st');
                if (ctx.mounted) setDialogState(() => isBusy = false);
                _notifyMessenger(
                  resolvedMessenger,
                  'تعذر نسخ الصورة. جرّب زر المشاركة أو نسخ النص.',
                );
              }
            }

            Future<void> handleShareImage() async {
              if (isBusy) return;
              final shareOrigin = _safeShareOrigin(ctx);
              final pngBytes = await _captureCardPngBytes(cardBoundaryKey);
              if (!ctx.mounted) return;
              setDialogState(() => isBusy = true);

              try {
                if (pngBytes == null) {
                  throw Exception('تعذر توليد صورة الآية');
                }
                await _sharePngBytes(pngBytes: pngBytes, shareOrigin: shareOrigin);
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                _notifyMessenger(
                  resolvedMessenger,
                  'تم فتح نافذة مشاركة صورة الآية',
                );
              } catch (e, st) {
                debugPrint('handleShareImage error: $e\n$st');
                if (ctx.mounted) setDialogState(() => isBusy = false);
                _notifyMessenger(
                  resolvedMessenger,
                  'حدث خطأ أثناء تجهيز صورة الآية للمشاركة.',
                );
              }
            }

            Future<void> handleSaveToGallery() async {
              if (isBusy) return;
              final shareOrigin = _safeShareOrigin(ctx);
              final pngBytes = await _captureCardPngBytes(cardBoundaryKey);
              if (!ctx.mounted) return;
              setDialogState(() => isBusy = true);

              try {
                if (pngBytes == null) {
                  throw Exception('تعذر توليد صورة الآية');
                }
                final fileName =
                    'jood_ayah_${widget.ayah.surahNumber}_${widget.ayah.numberInSurah}.png';
                if (Platform.isAndroid) {
                  final savedPath = await _imageChannel.invokeMethod<String>(
                    'saveImageToGallery',
                    {'bytes': pngBytes, 'fileName': fileName},
                  );
                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  _notifyMessenger(
                    resolvedMessenger,
                    savedPath != null
                        ? 'تم حفظ صورة الآية في المعرض ($savedPath)'
                        : 'تم حفظ صورة الآية بنجاح',
                  );
                  return;
                }
                await _sharePngBytes(pngBytes: pngBytes, shareOrigin: shareOrigin);
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                _notifyMessenger(
                  resolvedMessenger,
                  'تم تجهيز صورة الآية للحفظ والمشاركة',
                );
              } catch (e, st) {
                debugPrint('handleSaveToGallery error: $e\n$st');
                if (ctx.mounted) setDialogState(() => isBusy = false);
                _notifyMessenger(
                  resolvedMessenger,
                  'حدث خطأ أثناء حفظ الصورة: $e',
                );
              }
            }

            return Dialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // High-Resolution Capturable Verse Card (RepaintBoundary)
                    RepaintBoundary(
                      key: cardBoundaryKey,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D3B2E),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.gold, width: 2),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.gold.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.gold, width: 1),
                              ),
                              child: Text(
                                'سورة ${widget.ayah.surahName} • آية ${widget.ayah.numberInSurah}',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  color: AppColors.gold,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              '﴿ ${widget.ayah.text} ﴾',
                              textAlign: TextAlign.center,
                              textDirection: TextDirection.rtl,
                              style: const TextStyle(
                                fontFamily: 'UthmanicHafs',
                                fontSize: 21,
                                color: Colors.white,
                                height: 1.9,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppColors.gold,
                                  ),
                                  child: const SizedBox.expand(
                                    child: Align(
                                      alignment: Alignment(0.0, -0.35),
                                      child: Text(
                                        'ج',
                                        textHeightBehavior: TextHeightBehavior(
                                          applyHeightToFirstAscent: false,
                                          applyHeightToLastDescent: false,
                                        ),
                                        strutStyle: StrutStyle(
                                          forceStrutHeight: true,
                                          height: 1.0,
                                        ),
                                        style: TextStyle(
                                          fontFamily: 'Amiri',
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.deepEmerald,
                                          fontSize: 13,
                                          height: 1.0,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'تطبيق جَوِّدْ القرآني',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11.5,
                                    color: AppColors.gold,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.deepEmerald,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: isBusy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.image_outlined, size: 18),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('نسخ كصورة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            ),
                            onPressed: isBusy ? null : handleCopyImage,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.gold,
                              side: const BorderSide(color: AppColors.gold, width: 1.4),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.share_outlined, size: 18),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('مشاركة / حفظ', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            ),
                            onPressed: isBusy ? null : handleShareImage,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Theme.of(ctx).brightness == Brightness.dark
                              ? AppColors.accentGoldLight
                              : AppColors.deepEmerald,
                          side: BorderSide(
                            color: AppColors.gold.withValues(alpha: 0.7),
                            width: 1.2,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.download_rounded, size: 18, color: AppColors.gold),
                        label: const Text(
                          'حفظ الصورة في المعرض',
                          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        onPressed: isBusy ? null : handleSaveToGallery,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: TextButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: cardFormattedText));
                              Navigator.pop(dialogCtx);
                              _notifyMessenger(
                                resolvedMessenger,
                                'تم نسخ نص البطاقة إلى الحافظة',
                              );
                            },
                            icon: const Icon(Icons.copy_all, size: 16, color: AppColors.gold),
                            label: const Text(
                              'نسخ كنص منسّق',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showNoteEditorDialog(MushafPaperPalette palette) async {
    final ctrl = TextEditingController(text: _ayahNote ?? '');
    final messenger = ScaffoldMessenger.maybeOf(context);
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: palette.surfaceBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'ملاحظة على الآية (${widget.ayah.surahName}: ${widget.ayah.numberInSurah})',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: palette.textColor,
          ),
        ),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          autofocus: true,
          textDirection: TextDirection.rtl,
          style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5, color: palette.textColor),
          decoration: InputDecoration(
            hintText: 'اكتب تدبّراً أو تنبيهاً للتجويد والحفظ...',
            hintStyle: TextStyle(fontFamily: 'Cairo', color: palette.subtleText),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          if (_ayahNote != null && _ayahNote!.isNotEmpty)
            TextButton(
              onPressed: () async {
                await DatabaseHelper.instance.deleteAyahNote(
                  widget.ayah.surahNumber,
                  widget.ayah.numberInSurah,
                );
                if (mounted) setState(() => _ayahNote = null);
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                _notifyMessenger(messenger, 'تم حذف الملاحظة');
              },
              child: const Text(
                'حذف',
                style: TextStyle(fontFamily: 'Cairo', color: Colors.redAccent),
              ),
            ),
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
              final saved = ctrl.text.trim();
              await DatabaseHelper.instance.saveAyahNote(
                surahNumber: widget.ayah.surahNumber,
                ayahNumber: widget.ayah.numberInSurah,
                noteText: saved,
              );
              if (mounted) {
                setState(() => _ayahNote = saved.isEmpty ? null : saved);
              }
              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
              _notifyMessenger(
                messenger,
                saved.isEmpty ? 'تم مسح الملاحظة' : 'تم حفظ الملاحظة محلياً',
              );
            },
            child: const Text('حفظ', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Future<void> _fetchTafseer() async {
    if (_tafseerText != null || _isLoadingTafseer) return;

    setState(() => _isLoadingTafseer = true);
    final repo = ref.read(quranRepositoryProvider);
    final text = await repo.getAyahTafseer(widget.ayah.surahNumber, widget.ayah.numberInSurah);
    if (mounted) {
      setState(() {
        _tafseerText = text;
        _isLoadingTafseer = false;
      });
    }
  }
}
