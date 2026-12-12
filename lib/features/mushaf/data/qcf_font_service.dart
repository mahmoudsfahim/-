import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Four built-in CPAL palettes inside every QCF V4 COLR page font:
/// - Palette 0: Light paper + vivid Tajweed ink
/// - Palette 1: Dark background + crisp white/luminous Tajweed ink
/// - Palette 3: Light paper + classic black ink
/// - Palette 4: Dark background + classic white ink
enum QcfInkVariant {
  lightTajweed(0, 'lt'),
  darkTajweed(1, 'dt'),
  lightClassic(3, 'lc'),
  darkClassic(4, 'dc');

  final int paletteIndex;
  final String code;
  const QcfInkVariant(this.paletteIndex, this.code);

  static QcfInkVariant resolve({
    required bool isDark,
    required bool tajweedEnabled,
  }) {
    if (isDark) {
      return tajweedEnabled ? darkTajweed : darkClassic;
    }
    return tajweedEnabled ? lightTajweed : lightClassic;
  }
}

/// Manages dynamic loading, disk caching, CPAL theme adaptation, and bulk offline
/// download of official King Fahd Complex QCF V4 per-page TTF fonts (`p1`..`p604`).
class QcfFontService {
  static const int totalPages = 604;
  static const String _cdnBase =
      'https://verses.quran.foundation/fonts/quran/hafs/v4/colrv1/ttf';
  static const int _minValidFontBytes = 8 * 1024;

  final Dio _dio;
  final Future<Directory> Function()? _cacheDirResolver;

  Directory? _cachedDir;
  final Set<String> _loadedFamilies = {};
  final Map<String, Future<String?>> _inFlightLoads = {};
  final Map<int, Future<bool>> _inFlightDownloads = {};

  QcfFontService({
    Dio? dio,
    Future<Directory> Function()? cacheDirResolver,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 30),
                headers: const {'User-Agent': 'JoodQuranApp/1.0'},
              ),
            ),
        _cacheDirResolver = cacheDirResolver;

  static String fontUrlForPage(int pageNumber) =>
      '$_cdnBase/p${pageNumber.clamp(1, totalPages)}.ttf';

  static String fontFamilyName(int pageNumber, QcfInkVariant variant) =>
      'QcfV4_P${pageNumber}_${variant.code}';

  /// Returns the font family name synchronously if it has already been
  /// registered with [FontLoader] during this session.
  String? getLoadedFamilySync(int pageNumber, QcfInkVariant variant) {
    final fam = fontFamilyName(pageNumber, variant);
    return _loadedFamilies.contains(fam) ? fam : null;
  }

  Future<Directory?> _getFontsDir() async {
    if (_cachedDir != null) return _cachedDir!;
    try {
      if (_cacheDirResolver != null) {
        final dir = await _cacheDirResolver();
        if (!await dir.exists()) await dir.create(recursive: true);
        _cachedDir = dir;
        return dir;
      }
      final appDir = await getApplicationSupportDirectory();
      final fontsDir = Directory(p.join(appDir.path, 'qcf_v4_fonts'));
      if (!await fontsDir.exists()) {
        await fontsDir.create(recursive: true);
      }
      _cachedDir = fontsDir;
      return fontsDir;
    } catch (_) {
      return null;
    }
  }

  Future<File?> _fontFileForPage(int pageNumber) async {
    final dir = await _getFontsDir();
    if (dir == null) return null;
    return File(p.join(dir.path, 'p$pageNumber.ttf'));
  }

  /// Checks whether [pageNumber]'s QCF V4 `.ttf` font exists in offline storage.
  Future<bool> isPageCached(int pageNumber) async {
    if (pageNumber < 1 || pageNumber > totalPages) return false;
    try {
      final file = await _fontFileForPage(pageNumber);
      if (file == null) return false;
      return await file.exists() && (await file.length()) >= _minValidFontBytes;
    } catch (_) {
      return false;
    }
  }

  /// Counts how many of the 604 QCF V4 page fonts are cached locally offline.
  Future<int> countCachedPages() async {
    try {
      final dir = await _getFontsDir();
      if (dir == null || !await dir.exists()) return 0;
      int count = 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File) {
          final name = p.basename(entity.path);
          if (name.startsWith('p') && name.endsWith('.ttf')) {
            if ((await entity.length()) >= _minValidFontBytes) {
              count++;
            }
          }
        }
      }
      return count.clamp(0, totalPages);
    } catch (_) {
      return 0;
    }
  }

  /// Deletes all locally cached QCF V4 font files to reclaim device storage.
  Future<void> clearCache() async {
    try {
      final dir = await _getFontsDir();
      if (dir != null && await dir.exists()) {
        await dir.delete(recursive: true);
        await dir.create(recursive: true);
      }
      _loadedFamilies.clear();
    } catch (_) {}
  }

  /// Loads a QCF V4 page font into [FontLoader], downloading and caching it
  /// locally when [downloadIfMissing] is true. Returns `null` cleanly if offline
  /// or uncached so callers fall back smoothly to bundled UthmanicHafs Bold.
  Future<String?> ensurePageFont(
    int pageNumber,
    QcfInkVariant variant, {
    bool downloadIfMissing = true,
  }) async {
    if (pageNumber < 1 || pageNumber > totalPages) return null;
    final fam = fontFamilyName(pageNumber, variant);
    if (_loadedFamilies.contains(fam)) return fam;

    final existingLoad = _inFlightLoads[fam];
    if (existingLoad != null) return existingLoad;

    final future = _loadOrDownload(pageNumber, variant, fam, downloadIfMissing);
    _inFlightLoads[fam] = future;
    try {
      return await future;
    } finally {
      _inFlightLoads.remove(fam);
    }
  }

  Future<String?> _loadOrDownload(
    int pageNumber,
    QcfInkVariant variant,
    String fam,
    bool downloadIfMissing,
  ) async {
    final file = await _fontFileForPage(pageNumber);
    if (file == null) return null;
    bool cached = await file.exists() && (await file.length()) >= _minValidFontBytes;
    if (!cached) {
      if (!downloadIfMissing) return null;
      cached = await downloadPageFont(pageNumber);
      if (!cached) return null;
    }

    try {
      final rawBytes = await file.readAsBytes();
      if (rawBytes.length < _minValidFontBytes) return null;

      final adapted = patchCpalPalette(rawBytes, variant.paletteIndex);
      final byteData = ByteData.sublistView(adapted);
      final loader = FontLoader(fam)..addFont(Future.value(byteData));
      await loader.load();
      _loadedFamilies.add(fam);
      return fam;
    } catch (_) {
      return null;
    }
  }

  /// Downloads and atomically caches `p{pageNumber}.ttf` from Quran.com CDN.
  Future<bool> downloadPageFont(
    int pageNumber, {
    CancelToken? cancelToken,
  }) {
    if (pageNumber < 1 || pageNumber > totalPages) return Future.value(false);
    final inflight = _inFlightDownloads[pageNumber];
    if (inflight != null) return inflight;

    final future = _downloadToDisk(pageNumber, cancelToken: cancelToken);
    _inFlightDownloads[pageNumber] = future;
    return future.whenComplete(() => _inFlightDownloads.remove(pageNumber));
  }

  Future<bool> _downloadToDisk(
    int pageNumber, {
    CancelToken? cancelToken,
  }) async {
    File? tmpFile;
    try {
      final target = await _fontFileForPage(pageNumber);
      if (target == null) return false;
      if (await target.exists() && (await target.length()) >= _minValidFontBytes) {
        return true;
      }

      tmpFile = File('${target.path}.tmp');
      await _dio.download(
        fontUrlForPage(pageNumber),
        tmpFile.path,
        cancelToken: cancelToken,
      );

      if (await tmpFile.exists() && (await tmpFile.length()) >= _minValidFontBytes) {
        await tmpFile.rename(target.path);
        return true;
      }
      if (await tmpFile.exists()) await tmpFile.delete();
      return false;
    } catch (_) {
      try {
        if (tmpFile != null && await tmpFile.exists()) {
          await tmpFile.delete();
        }
      } catch (_) {}
      return false;
    }
  }

  /// Silently warms the cache for adjacent Mushaf pages + Page 1 (Basmalah).
  void prefetchNeighbors(int pageNumber, QcfInkVariant variant) {
    final targets = <int>{
      1,
      if (pageNumber + 1 <= totalPages) pageNumber + 1,
      if (pageNumber - 1 >= 1) pageNumber - 1,
    };
    for (final pNum in targets) {
      unawaited(ensurePageFont(pNum, variant, downloadIfMissing: true));
    }
  }

  /// Copies palette [targetPaletteIndex] into Palette 0 inside a QCF V4 TTF's
  /// `CPAL` table so Skia/Impeller renders the exact Dark or Classic ink mode
  /// natively using the single cached font file.
  @visibleForTesting
  static Uint8List patchCpalPalette(
    Uint8List ttfBytes,
    int targetPaletteIndex,
  ) {
    if (targetPaletteIndex <= 0 || ttfBytes.length < 16) return ttfBytes;

    final src = ByteData.sublistView(ttfBytes);
    final numTables = src.getUint16(4, Endian.big);
    if (12 + numTables * 16 > ttfBytes.length) return ttfBytes;

    int? cpalOffset;
    int cpalLength = 0;
    for (int i = 0; i < numTables; i++) {
      final rec = 12 + i * 16;
      // ASCII 'CPAL' = 0x4350414C
      if (src.getUint32(rec, Endian.big) == 0x4350414C) {
        cpalOffset = src.getUint32(rec + 8, Endian.big);
        cpalLength = src.getUint32(rec + 12, Endian.big);
        break;
      }
    }

    if (cpalOffset == null || cpalOffset + 12 > ttfBytes.length) {
      return ttfBytes;
    }

    final numEntries = src.getUint16(cpalOffset + 2, Endian.big);
    final numPalettes = src.getUint16(cpalOffset + 4, Endian.big);
    final numColorRecords = src.getUint16(cpalOffset + 6, Endian.big);
    final colorRecordsRelOffset = src.getUint32(cpalOffset + 8, Endian.big);

    if (targetPaletteIndex >= numPalettes ||
        numEntries == 0 ||
        cpalOffset + 12 + numPalettes * 2 > ttfBytes.length ||
        cpalLength < 12) {
      return ttfBytes;
    }

    final p0StartIdx = src.getUint16(cpalOffset + 12, Endian.big);
    final targetStartIdx =
        src.getUint16(cpalOffset + 12 + targetPaletteIndex * 2, Endian.big);
    if (p0StartIdx + numEntries > numColorRecords ||
        targetStartIdx + numEntries > numColorRecords) {
      return ttfBytes;
    }

    final byteCount = numEntries * 4;
    final p0BytePos = cpalOffset + colorRecordsRelOffset + p0StartIdx * 4;
    final targetBytePos = cpalOffset + colorRecordsRelOffset + targetStartIdx * 4;
    if (p0BytePos + byteCount > ttfBytes.length ||
        targetBytePos + byteCount > ttfBytes.length) {
      return ttfBytes;
    }

    final copy = Uint8List.fromList(ttfBytes);
    copy.setRange(p0BytePos, p0BytePos + byteCount, copy, targetBytePos);
    return copy;
  }
}

final qcfFontServiceProvider = Provider<QcfFontService>((ref) {
  return QcfFontService();
});

class QcfFontsDownloadState {
  final bool isDownloading;
  final int cachedCount;
  final int totalPages;
  final int failedCount;
  final String? error;

  const QcfFontsDownloadState({
    this.isDownloading = false,
    this.cachedCount = 0,
    this.totalPages = QcfFontService.totalPages,
    this.failedCount = 0,
    this.error,
  });

  bool get isComplete => cachedCount >= totalPages;
  double get progress =>
      totalPages == 0 ? 0.0 : (cachedCount / totalPages).clamp(0.0, 1.0);

  QcfFontsDownloadState copyWith({
    bool? isDownloading,
    int? cachedCount,
    int? failedCount,
    String? error,
  }) {
    return QcfFontsDownloadState(
      isDownloading: isDownloading ?? this.isDownloading,
      cachedCount: cachedCount ?? this.cachedCount,
      totalPages: totalPages,
      failedCount: failedCount ?? this.failedCount,
      error: error,
    );
  }
}

class QcfFontsDownloadNotifier extends StateNotifier<QcfFontsDownloadState> {
  final QcfFontService _service;
  CancelToken? _cancelToken;

  QcfFontsDownloadNotifier(this._service) : super(const QcfFontsDownloadState()) {
    refreshCount();
  }

  Future<void> refreshCount() async {
    final count = await _service.countCachedPages();
    if (!mounted) return;
    state = state.copyWith(cachedCount: count, error: null);
  }

  Future<void> downloadAllFonts() async {
    if (state.isDownloading) return;
    _cancelToken = CancelToken();
    final initialCount = await _service.countCachedPages();
    if (!mounted) return;

    state = state.copyWith(
      isDownloading: true,
      cachedCount: initialCount,
      failedCount: 0,
      error: null,
    );

    final pendingPages = <int>[];
    for (int pNum = 1; pNum <= QcfFontService.totalPages; pNum++) {
      if (!await _service.isPageCached(pNum)) {
        pendingPages.add(pNum);
      }
    }

    if (pendingPages.isEmpty) {
      if (mounted) {
        state = state.copyWith(
          isDownloading: false,
          cachedCount: QcfFontService.totalPages,
        );
      }
      return;
    }

    int completed = QcfFontService.totalPages - pendingPages.length;
    int failed = 0;
    int cursor = 0;
    const concurrency = 8;

    Future<void> worker() async {
      while (true) {
        if (_cancelToken?.isCancelled ?? true) return;
        if (cursor >= pendingPages.length) return;
        final pageNum = pendingPages[cursor++];
        final ok = await _service.downloadPageFont(
          pageNum,
          cancelToken: _cancelToken,
        );
        if (_cancelToken?.isCancelled ?? true) return;
        if (ok) {
          completed++;
        } else {
          failed++;
        }
        if (mounted) {
          state = state.copyWith(
            cachedCount: completed.clamp(0, QcfFontService.totalPages),
            failedCount: failed,
          );
        }
      }
    }

    try {
      await Future.wait(List.generate(concurrency, (_) => worker()));
      final finalCount = await _service.countCachedPages();
      if (!mounted) return;
      final cancelled = _cancelToken?.isCancelled ?? false;
      state = state.copyWith(
        isDownloading: false,
        cachedCount: finalCount,
        failedCount: failed,
        error: (!cancelled && failed > 0 && finalCount < QcfFontService.totalPages)
            ? 'تعذر تحميل $failed صفحة. تأكد من الاتصال بالإنترنت وأعد المحاولة.'
            : null,
      );
    } finally {
      _cancelToken = null;
    }
  }

  void cancelDownload() {
    _cancelToken?.cancel();
    if (mounted) {
      state = state.copyWith(isDownloading: false, error: null);
    }
  }

  Future<void> clearDownloadedFonts() async {
    if (state.isDownloading) cancelDownload();
    await _service.clearCache();
    if (mounted) {
      state = state.copyWith(cachedCount: 0, failedCount: 0, error: null);
    }
  }
}

final qcfFontsDownloadProvider =
    StateNotifierProvider<QcfFontsDownloadNotifier, QcfFontsDownloadState>((ref) {
  return QcfFontsDownloadNotifier(ref.watch(qcfFontServiceProvider));
});
