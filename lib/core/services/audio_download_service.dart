import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../features/audio/domain/models/reciter.dart';

class DownloadProgress {
  final int surahNumber;
  final int downloadedAyahs;
  final int totalAyahs;
  final double progress; // 0.0 .. 1.0
  final bool isDownloading;
  final String? error;

  bool get complete =>
      !isDownloading &&
      error == null &&
      totalAyahs > 0 &&
      downloadedAyahs == totalAyahs;

  const DownloadProgress({
    this.surahNumber = 0,
    this.downloadedAyahs = 0,
    this.totalAyahs = 0,
    this.progress = 0.0,
    this.isDownloading = false,
    this.error,
  });
}

class AudioDownloadService {
  final Dio _dio;
  final Future<Directory> Function() _documents;
  final int cacheLimitBytes;
  AudioDownloadService({
    Dio? dio,
    Future<Directory> Function()? documents,
    this.cacheLimitBytes = 100 * 1024 * 1024,
  }) : _documents = documents ?? getApplicationDocumentsDirectory,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 25),
             ),
           );

  CancelToken? _currentCancelToken;

  // Automatic prefetches live separately from explicit offline downloads.
  // Stop prefetching at the budget rather than evicting files in an active playlist.
  static const _cache = '_prefetch';
  Future<void>? _scan;
  int _used = 0;
  int _epoch = 0;
  Future<void> _measureCache(Directory cache) async {
    final epoch = _epoch;
    int size = 0;
    if (await cache.exists()) {
      await for (final entry in cache.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entry is File && entry.path.endsWith('.mp3')) {
          size += await entry.length();
        }
      }
    }
    if (epoch == _epoch) _used = size;
  }

  Future<Directory> _getAudioDir() async {
    final appDir = await _documents();
    final audioDir = Directory(p.join(appDir.path, 'quran_audio_offline'));
    if (!await audioDir.exists()) {
      await audioDir.create(recursive: true);
    }
    return audioDir;
  }

  String _formatFileName(int surahNumber, int ayahNumberInSurah) {
    final sStr = surahNumber.toString().padLeft(3, '0');
    final aStr = ayahNumberInSurah.toString().padLeft(3, '0');
    return '$sStr$aStr.mp3';
  }

  Future<bool> _valid(File file) async {
    if (!await file.exists() || await file.length() <= 500) return false;
    final handle = await file.open();
    try {
      final h = await handle.read(3);
      return h.length == 3 &&
          ((h[0] == 0x49 && h[1] == 0x44 && h[2] == 0x33) ||
              (h[0] == 0xff && (h[1] & 0xe0) == 0xe0));
    } finally {
      await handle.close();
    }
  }

  // Never expose partially written audio as a completed download.
  Future<void> _fetch(String url, File target, CancelToken? token) async {
    final part = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.part',
    );
    try {
      await _dio.download(url, part.path, cancelToken: token);
      if (token?.isCancelled == true || !await _valid(part)) {
        throw const FormatException('Incomplete audio');
      }
      await part.rename(target.path);
    } finally {
      if (await part.exists()) await part.delete();
    }
  }

  /// Get local File if ayah audio is already downloaded, or null
  Future<File?> getLocalAyahAudioFile(
    String reciterId,
    int surahNumber,
    int ayahNumberInSurah,
  ) async {
    try {
      final baseDir = await _getAudioDir();
      final filePath = p.join(
        baseDir.path,
        reciterId,
        _formatFileName(surahNumber, ayahNumberInSurah),
      );
      final file = File(filePath);
      if (await _valid(file)) return file;
      final cached = File(
        p.join(baseDir.path, _cache, reciterId, p.basename(filePath)),
      );
      if (await _valid(cached)) return cached;
    } catch (_) {}
    return null;
  }

  /// Transparently cache an ayah's audio file on-the-fly so repeated playback is instant and offline
  Future<File?> cacheAyahAudioOnTheFly(
    String reciterId,
    int surahNumber,
    int ayahNumberInSurah,
    String url,
  ) async {
    try {
      final epoch = _epoch;
      final existing = await getLocalAyahAudioFile(
        reciterId,
        surahNumber,
        ayahNumberInSurah,
      );
      if (existing != null) return existing;
      final base = await _getAudioDir();
      final cache = Directory(p.join(base.path, _cache));
      await (_scan ??= _measureCache(cache));
      if (epoch != _epoch || _used >= cacheLimitBytes) return null;
      final dir = await Directory(
        p.join(cache.path, reciterId),
      ).create(recursive: true);
      final file = File(
        p.join(dir.path, _formatFileName(surahNumber, ayahNumberInSurah)),
      );
      final part = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.part',
      );
      try {
        await _dio.download(url, part.path);
        if (!await _valid(part)) return null;
        final size = await part.length();
        if (epoch != _epoch || size + _used > cacheLimitBytes) return null;
        _used += size;
        try {
          await part.rename(file.path);
        } catch (_) {
          if (epoch == _epoch) _used -= size;
          rethrow;
        }
        return file;
      } finally {
        if (await part.exists()) await part.delete();
      }
    } catch (_) {}
    return null;
  }

  /// Check if a complete surah is downloaded locally
  Future<bool> isSurahDownloaded(
    String reciterId,
    int surahNumber,
    int totalAyahs,
  ) async {
    try {
      final baseDir = await _getAudioDir();
      final reciterDir = Directory(p.join(baseDir.path, reciterId));
      if (totalAyahs <= 0 || !await reciterDir.exists()) return false;

      for (int i = 1; i <= totalAyahs; i++) {
        final f = File(
          p.join(reciterDir.path, _formatFileName(surahNumber, i)),
        );
        if (!await _valid(f)) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Download all ayahs of a surah with progress tracking
  Stream<DownloadProgress> downloadSurah({
    required Reciter reciter,
    required int surahNumber,
    required int totalAyahs,
  }) async* {
    _currentCancelToken?.cancel();
    final token = CancelToken();
    _currentCancelToken = token;
    if (totalAyahs <= 0) {
      yield DownloadProgress(
        surahNumber: surahNumber,
        error: 'تعذّر تحديد عدد الآيات',
      );
      return;
    }

    final baseDir = await _getAudioDir();
    final reciterDir = Directory(p.join(baseDir.path, reciter.id));
    if (!await reciterDir.exists()) {
      await reciterDir.create(recursive: true);
    }

    yield DownloadProgress(
      surahNumber: surahNumber,
      downloadedAyahs: 0,
      totalAyahs: totalAyahs,
      progress: 0.0,
      isDownloading: true,
    );

    int successCount = 0;

    for (int a = 1; a <= totalAyahs; a++) {
      if (token.isCancelled) {
        yield DownloadProgress(
          surahNumber: surahNumber,
          downloadedAyahs: successCount,
          totalAyahs: totalAyahs,
          progress: successCount / totalAyahs,
          isDownloading: false,
          error: 'تم إلغاء التحميل',
        );
        return;
      }

      final fileName = _formatFileName(surahNumber, a);
      final destPath = p.join(reciterDir.path, fileName);
      final destFile = File(destPath);

      // Skip already downloaded files
      if (await _valid(destFile)) {
        successCount++;
        yield DownloadProgress(
          surahNumber: surahNumber,
          downloadedAyahs: successCount,
          totalAyahs: totalAyahs,
          progress: successCount / totalAyahs,
          isDownloading: true,
        );
        continue;
      }

      final url = reciter.getAyahAudioUrl(surahNumber, a);

      for (int attempt = 0; attempt < 2 && !token.isCancelled; attempt++) {
        try {
          await _fetch(url, destFile, token);
          successCount++;
          break;
        } catch (_) {
          if (attempt == 0 && !token.isCancelled) {
            await Future<void>.delayed(const Duration(seconds: 1));
          }
        }
      }
      if (token.isCancelled) return;

      yield DownloadProgress(
        surahNumber: surahNumber,
        downloadedAyahs: successCount,
        totalAyahs: totalAyahs,
        progress: successCount / totalAyahs,
        isDownloading: true,
      );
    }

    if (token.isCancelled) return;
    if (identical(token, _currentCancelToken)) _currentCancelToken = null;
    yield DownloadProgress(
      surahNumber: surahNumber,
      downloadedAyahs: successCount,
      totalAyahs: totalAyahs,
      progress: successCount / totalAyahs,
      error: successCount == totalAyahs
          ? null
          : 'لم يكتمل التحميل. المتبقي ${totalAyahs - successCount} آية. أعد المحاولة لتنزيل الناقص فقط.',
      isDownloading: false,
    );
  }

  void cancelDownload() {
    _currentCancelToken?.cancel('Cancelled by user');
    _currentCancelToken = null;
  }

  /// Delete all downloaded audio files for a specific surah
  Future<void> deleteSurahAudio(String reciterId, int surahNumber) async {
    try {
      final baseDir = await _getAudioDir();
      final prefix = surahNumber.toString().padLeft(3, '0');
      for (final parent in [baseDir.path, p.join(baseDir.path, _cache)]) {
        final dir = Directory(p.join(parent, reciterId));
        if (!await dir.exists()) continue;
        await for (final file in dir.list()) {
          if (file is File && p.basename(file.path).startsWith(prefix)) {
            await file.delete();
          }
        }
      }
      _epoch++;
      _scan = null;
    } catch (_) {}
  }

  /// Get total audio storage used in megabytes
  Future<double> getTotalAudioStorageMb() async {
    try {
      final baseDir = await _getAudioDir();
      int totalBytes = 0;
      await for (final file in baseDir.list(
        recursive: true,
        followLinks: false,
      )) {
        if (file is File) {
          totalBytes += await file.length();
        }
      }
      return totalBytes / (1024 * 1024);
    } catch (_) {
      return 0.0;
    }
  }

  /// Delete all audio files from device
  Future<void> clearAllAudio() async {
    cancelDownload();
    _epoch++;
    _scan = null;
    _used = 0;
    try {
      final baseDir = await _getAudioDir();
      if (await baseDir.exists()) {
        await baseDir.delete(recursive: true);
      }
    } catch (_) {}
  }
}

final audioDownloadServiceProvider = Provider<AudioDownloadService>((ref) {
  return AudioDownloadService();
});
