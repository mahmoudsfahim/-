import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:whisper_flutter_new/whisper_flutter_new.dart';

/// Offline Quran recitation ASR engine powered by Tarteel AI's fine-tuned
/// Whisper models (`tarteel-ai/whisper-tiny-ar-quran` bundled directly in APK,
/// with optional high-accuracy Base upgrade).
/// Runs 100% locally on Android/iOS without internet, API keys, or OS voice packs.
class QuranWhisperService {
  static const String _bundledAssetPath = 'assets/models/ggml-tiny.bin';
  static const int _minValidTinyBytes = 35 * 1024 * 1024;
  static const int _minValidBaseBytes = 40 * 1024 * 1024;

  static const String _baseUpgradeUrl =
      'https://huggingface.co/bilelmoussaoui/whisper-base-quran-ggml/resolve/main/ggml-base-quran-q5_1.bin';

  String? _lastError;
  String? get lastError => _lastError;

  Future<String> _getModelDir() async {
    final dir = Platform.isAndroid
        ? await getApplicationSupportDirectory()
        : await getApplicationDocumentsDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  Future<WhisperModel?> _getAvailableModel() async {
    try {
      final dir = await _getModelDir();
      final baseFile = File(WhisperModel.base.getPath(dir));
      if (await baseFile.exists() && await baseFile.length() >= _minValidBaseBytes) {
        return WhisperModel.base;
      }
      final tinyFile = File(WhisperModel.tiny.getPath(dir));
      if (await tinyFile.exists() && await tinyFile.length() >= _minValidTinyBytes) {
        return WhisperModel.tiny;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> isModelReady() async {
    return (await _getAvailableModel()) != null;
  }

  /// Copies the bundled 41.5 MB Tarteel Quran Tiny GGML model from APK assets
  /// into app storage once (< 0.5s, 100% offline).
  Future<bool> ensureBundledModelReady() async {
    _lastError = null;
    if (await isModelReady()) return true;

    try {
      final dir = await _getModelDir();
      final targetFile = File(WhisperModel.tiny.getPath(dir));
      final tmpFile = File('${targetFile.path}.copying');

      final byteData = await rootBundle.load(_bundledAssetPath);
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );

      if (bytes.length < _minValidTinyBytes) {
        _lastError = 'ملف نموذج التسميع المدمج غير مكتمل.';
        return false;
      }

      await tmpFile.writeAsBytes(bytes, flush: true);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await tmpFile.rename(targetFile.path);
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('QuranWhisperService ensureBundledModelReady error: $e');
      }
      _lastError = 'تعذر تجهيز نموذج التسميع المدمج: $e';
      return false;
    }
  }

  /// Optional download for the higher-accuracy Base Quran model (~57 MB).
  Future<bool> downloadBaseUpgrade({
    void Function(double progress, int receivedBytes, int totalBytes)? onProgress,
  }) async {
    _lastError = null;
    final dir = await _getModelDir();
    final targetFile = File(WhisperModel.base.getPath(dir));
    if (await targetFile.exists() && await targetFile.length() >= _minValidBaseBytes) {
      final len = await targetFile.length();
      onProgress?.call(1.0, len, len);
      return true;
    }

    final tmpFile = File('${targetFile.path}.downloading');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      if (await tmpFile.exists()) await tmpFile.delete();
      final req = await client.getUrl(Uri.parse(_baseUpgradeUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'JoodQuranApp/1.0');
      final resp = await req.close();
      if (resp.statusCode != 200) {
        _lastError = 'تعذر تحميل الترقية (HTTP ${resp.statusCode}).';
        return false;
      }
      final total = resp.contentLength;
      int received = 0;
      final sink = tmpFile.openWrite();
      await for (final chunk in resp) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call((received / total).clamp(0.0, 1.0), received, total);
        }
      }
      await sink.flush();
      await sink.close();

      final len = await tmpFile.length();
      if (len >= _minValidBaseBytes) {
        if (await targetFile.exists()) await targetFile.delete();
        await tmpFile.rename(targetFile.path);
        onProgress?.call(1.0, len, len);
        return true;
      }
      return false;
    } catch (e) {
      _lastError = 'تعذر تحميل نموذج الدقة العالية: $e';
      return false;
    } finally {
      client.close();
    }
  }

  /// Guarantees the WAV file is 16-bit PCM, Mono, 16000 Hz (required by whisper.cpp drwav).
  /// Converts any hardware rate (e.g. 44100/48000 Hz or stereo) cleanly in pure Dart.
  static Uint8List? normalizeWavTo16kMonoBytes(Uint8List rawBytes) {
    if (rawBytes.length < 44) return null;
    final bd = ByteData.sublistView(rawBytes);

    // Check RIFF & WAVE magic
    if (bd.getUint32(0, Endian.big) != 0x52494646 || // 'RIFF'
        bd.getUint32(8, Endian.big) != 0x57415645) {
      // 'WAVE'
      return null;
    }

    int offset = 12;
    int audioFormat = 1;
    int numChannels = 1;
    int sampleRate = 16000;
    int bitsPerSample = 16;
    int dataOffset = -1;
    int dataSize = 0;

    while (offset + 8 <= rawBytes.length) {
      final chunkId = bd.getUint32(offset, Endian.big);
      final chunkSize = bd.getUint32(offset + 4, Endian.little);
      final payloadStart = offset + 8;

      if (chunkId == 0x666D7420 && chunkSize >= 16 && payloadStart + 16 <= rawBytes.length) {
        // 'fmt '
        audioFormat = bd.getUint16(payloadStart, Endian.little);
        numChannels = bd.getUint16(payloadStart + 2, Endian.little);
        sampleRate = bd.getUint32(payloadStart + 4, Endian.little);
        bitsPerSample = bd.getUint16(payloadStart + 14, Endian.little);
      } else if (chunkId == 0x64617461) {
        // 'data'
        dataOffset = payloadStart;
        dataSize = chunkSize.clamp(0, rawBytes.length - payloadStart);
        break;
      }

      offset = payloadStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (dataOffset < 0 || dataSize <= 0 || audioFormat != 1 || bitsPerSample != 16 || numChannels < 1) {
      return null;
    }

    // Already clean standard 16kHz Mono 16-bit PCM with canonical 44-byte header
    if (sampleRate == 16000 && numChannels == 1 && dataOffset == 44) {
      return rawBytes;
    }

    final bytesPerFrame = numChannels * 2;
    final inputFrames = dataSize ~/ bytesPerFrame;
    if (inputFrames <= 0) return null;

    // Downmix to mono Int16
    final mono = Float32List(inputFrames);
    for (int i = 0; i < inputFrames; i++) {
      int sum = 0;
      final base = dataOffset + i * bytesPerFrame;
      for (int c = 0; c < numChannels; c++) {
        sum += bd.getInt16(base + c * 2, Endian.little);
      }
      mono[i] = sum / numChannels;
    }

    // Linearly resample to 16000 Hz
    final int outFrames = sampleRate == 16000
        ? inputFrames
        : ((inputFrames * 16000) / sampleRate).round().clamp(1, 16000 * 180);
    final outPcmBytes = outFrames * 2;
    final out = Uint8List(44 + outPcmBytes);
    final obd = ByteData.sublistView(out);

    // RIFF header
    obd.setUint32(0, 0x52494646, Endian.big); // 'RIFF'
    obd.setUint32(4, 36 + outPcmBytes, Endian.little);
    obd.setUint32(8, 0x57415645, Endian.big); // 'WAVE'
    // fmt chunk
    obd.setUint32(12, 0x666D7420, Endian.big); // 'fmt '
    obd.setUint32(16, 16, Endian.little);
    obd.setUint16(20, 1, Endian.little); // PCM
    obd.setUint16(22, 1, Endian.little); // Mono
    obd.setUint32(24, 16000, Endian.little);
    obd.setUint32(28, 32000, Endian.little); // byteRate = 16000 * 2
    obd.setUint16(32, 2, Endian.little); // blockAlign
    obd.setUint16(34, 16, Endian.little);
    // data chunk
    obd.setUint32(36, 0x64617461, Endian.big); // 'data'
    obd.setUint32(40, outPcmBytes, Endian.little);

    if (sampleRate == 16000) {
      for (int i = 0; i < outFrames; i++) {
        obd.setInt16(44 + i * 2, mono[i].round().clamp(-32768, 32767), Endian.little);
      }
    } else {
      final ratio = sampleRate / 16000.0;
      for (int i = 0; i < outFrames; i++) {
        final pos = i * ratio;
        final idx0 = pos.floor().clamp(0, inputFrames - 1);
        final idx1 = (idx0 + 1).clamp(0, inputFrames - 1);
        final frac = pos - idx0;
        final sample = mono[idx0] * (1.0 - frac) + mono[idx1] * frac;
        obd.setInt16(44 + i * 2, sample.round().clamp(-32768, 32767), Endian.little);
      }
    }

    return out;
  }

  Future<String?> transcribeAudio(String wavPath) async {
    _lastError = null;
    String? tempNormalizedPath;

    try {
      var model = await _getAvailableModel();
      if (model == null) {
        final copied = await ensureBundledModelReady();
        if (!copied) {
          _lastError ??= 'تعذر تجهيز محرك التسميع القرآني.';
          return null;
        }
        model = await _getAvailableModel();
      }
      if (model == null) {
        _lastError = 'نموذج التسميع القرآني غير جاهز.';
        return null;
      }

      final audioFile = File(wavPath);
      if (!await audioFile.exists() || await audioFile.length() < 1024) {
        _lastError = 'ملف التسجيل قصير جداً أو فارغ.';
        return null;
      }

      final rawBytes = await audioFile.readAsBytes();
      final normalizedBytes = normalizeWavTo16kMonoBytes(rawBytes);
      String targetAudioPath = wavPath;

      if (normalizedBytes != null && !identical(normalizedBytes, rawBytes)) {
        tempNormalizedPath = '$wavPath.16k.wav';
        await File(tempNormalizedPath).writeAsBytes(normalizedBytes, flush: true);
        targetAudioPath = tempNormalizedPath;
      }

      final modelDir = await _getModelDir();
      final whisper = Whisper(
        model: model,
        modelDir: modelDir,
      );

      final res = await whisper.transcribe(
        transcribeRequest: TranscribeRequest(
          audio: targetAudioPath,
          language: 'ar',
          isTranslate: false,
          isNoTimestamps: true,
          isSpecialTokens: false,
          threads: 4,
        ),
      );

      final cleaned = res.text
          .replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      return cleaned;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('QuranWhisperService transcribe error: $e');
      }
      _lastError = 'تعذر تحليل التسجيل محلياً: $e';
      return null;
    } finally {
      if (tempNormalizedPath != null) {
        try {
          final f = File(tempNormalizedPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }
}
