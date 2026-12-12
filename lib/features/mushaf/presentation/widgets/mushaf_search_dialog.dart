import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/data/quran_data_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/quran_repository.dart';
import '../../domain/models/ayah.dart';

class MushafSearchDialog extends ConsumerStatefulWidget {
  final Function(int pageNumber, int? surahNumber, int? ayahNumber) onSelectResult;

  const MushafSearchDialog({super.key, required this.onSelectResult});

  @override
  ConsumerState<MushafSearchDialog> createState() => _MushafSearchDialogState();
}

class _MushafSearchDialogState extends ConsumerState<MushafSearchDialog> {
  final TextEditingController _controller = TextEditingController();
  List<Ayah> _ayahResults = [];
  bool _isSearching = false;

  @override
  Widget build(BuildContext context) {
    final quranData = ref.watch(quranDataProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final query = _controller.text.trim();

    // Surah matches by normalized name
    final normQuery = QuranRepository.normalizeArabic(query);
    final matchedSurahs = normQuery.isEmpty
        ? []
        : quranData.surahs
            .where((s) => QuranRepository.normalizeArabic(s.name).contains(normQuery))
            .toList();

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: const EdgeInsets.all(16),
        constraints: const BoxConstraints(maxHeight: 550, maxWidth: 450),
        child: Column(
          children: [
            // Header with search input
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'ابحث عن سورة أو كلمة في القرآن...',
                      prefixIcon: const Icon(Icons.search, color: AppColors.gold),
                      suffixIcon: query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _controller.clear();
                                setState(() {
                                  _ayahResults = [];
                                });
                              },
                            )
                          : null,
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (val) {
                      setState(() {});
                      _performAyahSearch(val);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Results List
            Expanded(
              child: query.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search, size: 48, color: isDark ? Colors.white24 : Colors.grey[300]),
                          const SizedBox(height: 8),
                          Text(
                            'اكتب كلمة أو اسم سورة للبحث الفوري',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              color: isDark ? Colors.white60 : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      children: [
                        // Surah matches section
                        if (matchedSurahs.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                            child: Text(
                              'السور (${matchedSurahs.length})',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: AppColors.gold,
                              ),
                            ),
                          ),
                          ...matchedSurahs.map((surah) {
                            return ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                radius: 14,
                                backgroundColor: AppColors.gold.withValues(alpha: 0.15),
                                child: Text(
                                  '${surah.number}',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.adaptiveHeading(isDark),
                                  ),
                                ),
                              ),
                              title: Text('سورة ${surah.name}', style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.bold, fontSize: 16)),
                              subtitle: Text('${surah.revelationType} • ${surah.numberOfAyahs} آيات', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                              trailing: Text('صـ ${surah.pageNumber}', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: AppColors.gold)),
                              onTap: () {
                                Navigator.pop(context);
                                widget.onSelectResult(surah.pageNumber, surah.number, 1);
                              },
                            );
                          }),
                          const Divider(),
                        ],

                        // Ayahs matches section
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'الآيات الكريمة',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: AppColors.adaptiveHeading(isDark),
                                ),
                              ),
                              if (_isSearching)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                            ],
                          ),
                        ),
                        if (_ayahResults.isEmpty && !_isSearching)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Center(
                              child: Text(
                                matchedSurahs.isNotEmpty ? 'اضغط على السورة أعلاه للانتقال' : 'لم يتم العثور على آيات مطابقة',
                                style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                              ),
                            ),
                          )
                        else
                          ..._ayahResults.map((ayah) {
                            return Card(
                              margin: const EdgeInsets.only(bottom: 6),
                              elevation: 0.5,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              child: ListTile(
                                dense: true,
                                title: Text(
                                  '﴿ ${ayah.text} ﴾',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'AmiriQuran',
                                    fontSize: 16,
                                  ),
                                ),
                                subtitle: Text(
                                  'سورة ${ayah.surahName} • آية ${ayah.numberInSurah}',
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: AppColors.gold, fontWeight: FontWeight.bold),
                                ),
                                trailing: Text('صـ ${ayah.page}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12)),
                                onTap: () {
                                  Navigator.pop(context);
                                  widget.onSelectResult(ayah.page, ayah.surahNumber, ayah.numberInSurah);
                                },
                              ),
                            );
                          }),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _performAyahSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      setState(() {
        _ayahResults = [];
        _isSearching = false;
      });
      return;
    }

    setState(() => _isSearching = true);
    final repo = ref.read(quranRepositoryProvider);
    final results = await repo.searchQuran(trimmed);
    if (mounted && _controller.text.trim() == trimmed) {
      setState(() {
        _ayahResults = results;
        _isSearching = false;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
