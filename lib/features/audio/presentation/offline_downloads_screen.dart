import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/quran_data_provider.dart';
import '../../../core/services/audio_download_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../audio/domain/models/reciter.dart';
import '../../quran/domain/models/surah.dart';
import '../../settings/presentation/settings_screen.dart';

class OfflineDownloadsScreen extends ConsumerStatefulWidget {
  const OfflineDownloadsScreen({super.key});

  @override
  ConsumerState<OfflineDownloadsScreen> createState() =>
      _OfflineDownloadsScreenState();
}

class _OfflineDownloadsScreenState
    extends ConsumerState<OfflineDownloadsScreen> {
  String? _selectedReciterId;
  String _searchQuery = '';
  final Set<int> _downloadedSurahs = {};
  double _storageMb = 0.0;
  bool _loadingStatus = true;

  int? _activeDownloadSurah;
  DownloadProgress? _activeProgress;
  StreamSubscription<DownloadProgress>? _downloadSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshStatus();
    });
  }

  @override
  void dispose() {
    _downloadSub?.cancel();
    super.dispose();
  }

  Future<void> _refreshStatus() async {
    final quranData = ref.read(quranDataProvider);
    final dlService = ref.read(audioDownloadServiceProvider);
    final String reciterId = _selectedReciterId ??
        (quranData.reciters.isNotEmpty
            ? quranData.reciters
                .firstWhere(
                  (r) => r.id == ref.read(selectedReciterIdProvider),
                  orElse: () => quranData.reciters.first,
                )
                .id
            : ref.read(selectedReciterIdProvider));

    if (mounted) setState(() => _loadingStatus = true);

    final found = <int>{};
    for (final s in quranData.surahs) {
      if (await dlService.isSurahDownloaded(reciterId, s.number, s.numberOfAyahs)) {
        found.add(s.number);
      }
    }
    final mb = await dlService.getTotalAudioStorageMb();
    if (!mounted) return;
    setState(() {
      _downloadedSurahs
        ..clear()
        ..addAll(found);
      _storageMb = mb;
      _loadingStatus = false;
    });
  }

  void _startDownload(Reciter reciter, Surah surah) {
    final dlService = ref.read(audioDownloadServiceProvider);
    _downloadSub?.cancel();
    setState(() {
      _activeDownloadSurah = surah.number;
      _activeProgress = DownloadProgress(
        surahNumber: surah.number,
        totalAyahs: surah.numberOfAyahs,
        isDownloading: true,
      );
    });

    _downloadSub = dlService
        .downloadSurah(
          reciter: reciter,
          surahNumber: surah.number,
          totalAyahs: surah.numberOfAyahs,
        )
        .listen(
      (prog) {
        if (!mounted) return;
        setState(() => _activeProgress = prog);
        if (!prog.isDownloading) {
          if (prog.error != null) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(prog.error!)));
          }
          setState(() {
            _activeDownloadSurah = null;
            _activeProgress = null;
          });
          _refreshStatus();
        }
      },
      onError: (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر حفظ الملفات. راجع المساحة المتاحة.')),
        );
        setState(() {
          _activeDownloadSurah = null;
          _activeProgress = null;
        });
      },
      onDone: () {
        if (!mounted) return;
        if (_activeDownloadSurah == surah.number) {
          setState(() {
            _activeDownloadSurah = null;
            _activeProgress = null;
          });
          _refreshStatus();
        }
      },
    );
  }

  void _cancelDownload() {
    ref.read(audioDownloadServiceProvider).cancelDownload();
    _downloadSub?.cancel();
    setState(() {
      _activeDownloadSurah = null;
      _activeProgress = null;
    });
  }

  Future<void> _deleteSurah(String reciterId, Surah surah) async {
    await ref
        .read(audioDownloadServiceProvider)
        .deleteSurahAudio(reciterId, surah.number);
    await _refreshStatus();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final quranData = ref.watch(quranDataProvider);
    final preferredReciterId = ref.watch(selectedReciterIdProvider);
    final effectiveReciterId = _selectedReciterId ?? preferredReciterId;
    final reciters = quranData.reciters;
    final activeReciter = reciters.isEmpty
        ? null
        : reciters.firstWhere(
            (r) => r.id == effectiveReciterId,
            orElse: () => reciters.first,
          );

    final filteredSurahs = quranData.surahs.where((s) {
      if (_searchQuery.trim().isEmpty) return true;
      return s.name.contains(_searchQuery.trim()) ||
          s.number.toString() == _searchQuery.trim();
    }).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('تحميل التلاوات (أوفلاين)'),
          actions: [
            if (_storageMb > 0.05)
              IconButton(
                tooltip: 'حذف جميع التلاوات المحمّلة',
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => Directionality(
                      textDirection: TextDirection.rtl,
                      child: AlertDialog(
                        title: const Text('حذف التلاوات المحمّلة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        content: Text(
                          'سيتم حذف جميع الملفات الصوتية المحفوظة (${_storageMb.toStringAsFixed(1)} ميجابايت).',
                          style: const TextStyle(fontFamily: 'Cairo'),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: Colors.red),
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('حذف الكل', style: TextStyle(fontFamily: 'Cairo')),
                          ),
                        ],
                      ),
                    ),
                  );
                  if (confirm == true) {
                    await ref.read(audioDownloadServiceProvider).clearAllAudio();
                    await _refreshStatus();
                  }
                },
              ),
          ],
        ),
        body: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF15251E) : AppColors.creamPaper,
                border: Border(
                  bottom: BorderSide(color: AppColors.gold.withValues(alpha: 0.25)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (reciters.isNotEmpty && activeReciter != null)
                    DropdownButtonFormField<String>(
                      key: ValueKey(activeReciter.id),
                      initialValue: activeReciter.id,
                      isExpanded: true,
                      dropdownColor:
                          isDark ? AppColors.surfaceDark : Colors.white,
                      decoration: InputDecoration(
                        labelText: 'اختر القارئ',
                        labelStyle: const TextStyle(fontFamily: 'Cairo'),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                      selectedItemBuilder: (context) => reciters
                          .map((r) => _buildReciterSelectorRow(r, isDark: isDark))
                          .toList(),
                      items: reciters
                          .map(
                            (r) => DropdownMenuItem<String>(
                              value: r.id,
                              child: _buildReciterSelectorRow(
                                r,
                                isDark: isDark,
                                showCheck: r.id == activeReciter.id,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val == null) return;
                        _cancelDownload();
                        setState(() => _selectedReciterId = val);
                        _refreshStatus();
                      },
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          decoration: InputDecoration(
                            hintText: 'ابحث باسم السورة أو رقمها...',
                            hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                            prefixIcon: const Icon(Icons.search, size: 20),
                            isDense: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                          onChanged: (v) => setState(() => _searchQuery = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${_storageMb.toStringAsFixed(1)} MB',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.adaptiveHeading(isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_loadingStatus)
              const LinearProgressIndicator(minHeight: 2, color: AppColors.gold),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: filteredSurahs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final surah = filteredSurahs[index];
                  final isDownloaded = _downloadedSurahs.contains(surah.number);
                  final isDownloadingThis = _activeDownloadSurah == surah.number;
                  final prog = isDownloadingThis ? _activeProgress : null;

                  return Card(
                    elevation: 0.4,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: isDownloaded
                            ? AppColors.emerald.withValues(alpha: 0.45)
                            : AppColors.gold.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: AppColors.gold.withValues(alpha: 0.14),
                                child: Text(
                                  '${surah.number}',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.gold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'سورة ${surah.name}',
                                      style: const TextStyle(
                                        fontFamily: 'Amiri',
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      '${surah.numberOfAyahs} آية • ${isDownloaded ? 'محمّلة للاستماع أوفلاين' : 'متاحة للتحميل'}',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 11,
                                        color: isDownloaded
                                            ? AppColors.emerald
                                            : (isDark ? Colors.white60 : AppColors.textSecondary),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isDownloadingThis)
                                IconButton(
                                  tooltip: 'إلغاء التحميل',
                                  icon: const Icon(Icons.close_rounded, color: Colors.red),
                                  onPressed: _cancelDownload,
                                )
                              else if (isDownloaded && activeReciter != null)
                                IconButton(
                                  tooltip: 'حذف السورة',
                                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                                  onPressed: () => _deleteSurah(activeReciter.id, surah),
                                )
                              else if (activeReciter != null)
                                IconButton(
                                  tooltip: 'تحميل السورة',
                                  icon: const Icon(Icons.cloud_download_outlined, color: AppColors.gold),
                                  onPressed: _activeDownloadSurah == null
                                      ? () => _startDownload(activeReciter, surah)
                                      : null,
                                ),
                            ],
                          ),
                          if (isDownloadingThis && prog != null) ...[
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: prog.progress.clamp(0.0, 1.0),
                              color: AppColors.gold,
                              backgroundColor: AppColors.gold.withValues(alpha: 0.15),
                            ),
                            const SizedBox(height: 2),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: Text(
                                '${prog.downloadedAyahs} / ${prog.totalAyahs} آية',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReciterSelectorRow(
    Reciter reciter, {
    required bool isDark,
    bool showCheck = false,
  }) {
    return Row(
      textDirection: TextDirection.rtl,
      children: [
        const Icon(
          Icons.record_voice_over_outlined,
          color: AppColors.gold,
          size: 20,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            reciter.name,
            textAlign: TextAlign.right,
            textDirection: TextDirection.rtl,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13.5,
              fontWeight: showCheck ? FontWeight.bold : FontWeight.w500,
              color: showCheck ? AppColors.adaptiveHeading(isDark) : null,
            ),
          ),
        ),
        if (showCheck) ...[
          const SizedBox(width: 8),
          Icon(
            Icons.check_rounded,
            size: 18,
            color: AppColors.adaptiveHeading(isDark),
          ),
        ],
      ],
    );
  }
}