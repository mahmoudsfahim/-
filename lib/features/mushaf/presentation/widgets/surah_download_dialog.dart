import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/data/quran_data_provider.dart';
import '../../../../core/services/audio_download_service.dart';
import '../../../../core/services/audio_player_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../audio/domain/models/reciter.dart';

class SurahDownloadDialog extends ConsumerStatefulWidget {
  final int surahNumber;
  final String surahName;

  const SurahDownloadDialog({
    super.key,
    required this.surahNumber,
    required this.surahName,
  });

  @override
  ConsumerState<SurahDownloadDialog> createState() => _SurahDownloadDialogState();
}

class _SurahDownloadDialogState extends ConsumerState<SurahDownloadDialog> {
  StreamSubscription<DownloadProgress>? _downloadSub;
  DownloadProgress _progress = const DownloadProgress();
  bool _isChecking = true;
  bool _isDownloaded = false;
  Reciter? _selectedReciter;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  void _checkStatus() async {
    final audioState = ref.read(quranAudioProvider);
    final quranData = ref.read(quranDataProvider);
    final reciter = audioState.reciter ??
        (quranData.reciters.isNotEmpty ? quranData.reciters.first : null);

    _selectedReciter = reciter;
    if (reciter != null) {
      final surah = quranData.getSurahByNumber(widget.surahNumber);
      final totalAyahs = surah?.numberOfAyahs ?? 0;
      final isDownloaded = await ref
          .read(audioDownloadServiceProvider)
          .isSurahDownloaded(reciter.id, widget.surahNumber, totalAyahs);

      if (mounted) {
        setState(() {
          _isDownloaded = isDownloaded;
          _isChecking = false;
        });
      }
    } else {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  void _startDownload() {
    final reciter = _selectedReciter;
    if (reciter == null) return;

    final quranData = ref.read(quranDataProvider);
    final surah = quranData.getSurahByNumber(widget.surahNumber);
    final totalAyahs = surah?.numberOfAyahs ?? 0;

    final stream = ref.read(audioDownloadServiceProvider).downloadSurah(
          reciter: reciter,
          surahNumber: widget.surahNumber,
          totalAyahs: totalAyahs,
        );

    _downloadSub = stream.listen((prog) {
      if (mounted) {
        setState(() {
          _progress = prog;
          if (prog.complete) {
            _isDownloaded = true;
          }
        });
      }
    }, onError: (Object error) {
      if (!mounted) return;
      setState(() {
        _progress = const DownloadProgress(error: 'تعذّر حفظ الملفات. راجع المساحة المتاحة.');
      });
    });
  }

  void _cancelDownload() {
    ref.read(audioDownloadServiceProvider).cancelDownload();
    _downloadSub?.cancel();
    setState(() {
      _progress = const DownloadProgress();
    });
  }

  void _deleteAudio() async {
    final reciter = _selectedReciter;
    if (reciter == null) return;

    await ref
        .read(audioDownloadServiceProvider)
        .deleteSurahAudio(reciter.id, widget.surahNumber);

    if (mounted) {
      setState(() {
        _isDownloaded = false;
        _progress = const DownloadProgress();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف الملفات الصوتية بنجاح')),
      );
    }
  }

  @override
  void dispose() {
    _downloadSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const Icon(Icons.download_for_offline, color: AppColors.gold),
          const SizedBox(width: 8),
          Text(
            'تحميل سورة ${widget.surahName}',
            style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ],
      ),
      content: _isChecking
          ? const SizedBox(
              height: 100,
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_selectedReciter != null)
                  Text(
                    'القارئ: ${_selectedReciter!.name}',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      color: isDark ? Colors.white70 : AppColors.textSecondary,
                    ),
                  ),
                const SizedBox(height: 12),
                if (_progress.error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _progress.error!,
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.red),
                    ),
                  ),
                ] else if (_progress.isDownloading) ...[
                  Text(
                    'جاري تحميل الآيات: ${_progress.downloadedAyahs} / ${_progress.totalAyahs}',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: _progress.progress,
                    backgroundColor: Colors.grey.withValues(alpha: 0.2),
                    color: AppColors.gold,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${(_progress.progress * 100).toInt()}%',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ] else if (_isDownloaded) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.check_circle, color: Colors.green),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'السورة محملة بالكامل ومتاحة للتشغيل بدون إنترنت.',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.green),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  const Text(
                    'يمكنك تحميل جميع آيات هذه السورة لتشغيلها في أي وقت بدون الحاجة للاتصال بالإنترنت.',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.5),
                  ),
                ],
              ],
            ),
      actions: [
        if (_progress.isDownloading)
          TextButton(
            onPressed: _cancelDownload,
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', color: Colors.red)),
          )
        else if (_isDownloaded)
          TextButton.icon(
            icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
            label: const Text('حذف الصوت وتوفير المساحة', style: TextStyle(fontFamily: 'Cairo', color: Colors.red)),
            onPressed: _deleteAudio,
          )
        else
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.deepEmerald,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.download, size: 18),
            label: Text(_progress.error == null ? 'بدء التحميل' : 'إعادة المحاولة', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            onPressed: _startDownload,
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo')),
        ),
      ],
    );
  }
}
