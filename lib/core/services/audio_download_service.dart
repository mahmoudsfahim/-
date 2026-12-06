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
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 25),
    ),
  );

  CancelToken? _currentCancelToken;

  Future<Directory> _getAudioDir() async {
    final appDir = await getApplicationDocumentsDirectory();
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
      if (await file.exists() && (await file.length()) > 500) {
        return file;
      }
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
      final baseDir = await _getAudioDir();
      final reciterDir = Directory(p.join(baseDir.path, reciterId));
      if (!await reciterDir.exists()) {
        await reciterDir.create(recursive: true);
      }
      final filePath = p.join(reciterDir.path, _formatFileName(surahNumber, ayahNumberInSurah));
      final file = File(filePath);
      if (await file.exists() && await file.length() > 500) {
        return file;
      }

      final tempPath = '$filePath.tmp';
      await _dio.download(url, tempPath);
      final tempFile = File(tempPath);
      if (await tempFile.exists() && await tempFile.length() > 500) {
        await tempFile.rename(filePath);
        return File(filePath);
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
      if (!await reciterDir.exists()) return false;

      for (int i = 1; i <= totalAyahs; i++) {
        final f = File(p.join(reciterDir.path, _formatFileName(surahNumber, i)));
        if (!await f.exists()) return false;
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
    _currentCancelToken = CancelToken();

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
      if (_currentCancelToken?.isCancelled ?? false) {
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
      if (await destFile.exists() && (await destFile.length()) > 500) {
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

      try {
        await _dio.download(
          url,
          destPath,
          cancelToken: _currentCancelToken,
        );
        successCount++;
      } catch (e) {
        if (e is DioException && CancelToken.isCancel(e)) {
          return;
        }
        // Retry once with 1 second delay
        await Future.delayed(const Duration(seconds: 1));
        try {
          await _dio.download(url, destPath, cancelToken: _currentCancelToken);
          successCount++;
        } catch (_) {
          // If individual ayah fails, proceed with warning
        }
      }

      yield DownloadProgress(
        surahNumber: surahNumber,
        downloadedAyahs: successCount,
        totalAyahs: totalAyahs,
        progress: successCount / totalAyahs,
        isDownloading: true,
      );
    }

    yield DownloadProgress(
      surahNumber: surahNumber,
      downloadedAyahs: successCount,
      totalAyahs: totalAyahs,
      progress: 1.0,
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
      final reciterDir = Directory(p.join(baseDir.path, reciterId));
      if (!await reciterDir.exists()) return;

      final sStr = surahNumber.toString().padLeft(3, '0');
      final entities = await reciterDir.list().toList();
      for (final e in entities) {
        if (e is File && p.basename(e.path).startsWith(sStr)) {
          await e.delete();
        }
      }
    } catch (_) {}
  }

  /// Get total audio storage used in megabytes
  Future<double> getTotalAudioStorageMb() async {
    try {
      final baseDir = await _getAudioDir();
      int totalBytes = 0;
      await for (final file in baseDir.list(recursive: true, followLinks: false)) {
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
